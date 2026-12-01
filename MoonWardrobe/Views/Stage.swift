import SceneKit
import SwiftUI
import UIKit

/// 舞台背景。
enum Backdrop: String, CaseIterable, Identifiable {
    case studio, sunset, night, sakura, mint
    var id: String { rawValue }
    var title: String {
        switch self {
        case .studio: return "影棚"
        case .sunset: return "日落"
        case .night: return "夜空"
        case .sakura: return "樱花"
        case .mint: return "薄荷"
        }
    }
    var colors: (UIColor, UIColor) {
        switch self {
        case .studio: return (UIColor(hex: 0xF4F1F8), UIColor(hex: 0xD8D2E6))
        case .sunset: return (UIColor(hex: 0xFFB88C), UIColor(hex: 0xDE6262))
        case .night: return (UIColor(hex: 0x2C3E70), UIColor(hex: 0x0B1026))
        case .sakura: return (UIColor(hex: 0xFFE4EC), UIColor(hex: 0xF7A8C4))
        case .mint: return (UIColor(hex: 0xE0F7EF), UIColor(hex: 0x8FD3C1))
        }
    }

    func image() -> UIImage {
        let (top, bottom) = colors
        let size = CGSize(width: 8, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }
}

/// 换装舞台：场景、灯光、相机和当前角色。所有页面共用一个。
@MainActor
@Observable
final class Stage {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let pedestal = SCNNode()
    private(set) var avatar: Avatar
    var backdrop: Backdrop = .studio { didSet { applyBackdrop() } }
    /// 动作预览（拍照页）
    @ObservationIgnored private var player: MoveEvaluator?
    @ObservationIgnored private var playStart: TimeInterval = 0
    @ObservationIgnored weak var view: SCNView?
    var loadingAvatar = false
    var avatarError: String?

    init() {
        avatar = Avatar(preset: .standard, skin: .light)
        setupScene()
        pedestal.addChildNode(avatar.root)
    }

    private func setupScene() {
        let cam = SCNCamera()
        cam.fieldOfView = 32
        cam.zNear = 0.05
        cam.wantsHDR = true
        cam.bloomIntensity = 0.2
        cameraNode.camera = cam
        cameraNode.simdPosition = SIMD3(0, 1.05, 4.6)
        cameraNode.look(at: SCNVector3(0, 0.95, 0))
        scene.rootNode.addChildNode(cameraNode)

        let key = SCNNode()
        key.light = SCNLight()
        key.light!.type = .directional
        key.light!.intensity = 900
        key.light!.castsShadow = true
        key.light!.shadowMode = .deferred
        key.light!.shadowColor = UIColor.black.withAlphaComponent(0.25)
        key.light!.shadowRadius = 6
        key.simdEulerAngles = SIMD3(-0.9, 0.5, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light!.type = .ambient
        fill.light!.intensity = 450
        scene.rootNode.addChildNode(fill)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light!.type = .directional
        rim.light!.intensity = 500
        rim.simdEulerAngles = SIMD3(-0.3, .pi, 0)
        scene.rootNode.addChildNode(rim)

        let disc = SCNCylinder(radius: 0.75, height: 0.04)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor.white.withAlphaComponent(0.85)
        m.roughness.contents = 0.25
        disc.firstMaterial = m
        let discNode = SCNNode(geometry: disc)
        discNode.simdPosition = SIMD3(0, -0.02, 0)
        pedestal.addChildNode(discNode)
        scene.rootNode.addChildNode(pedestal)
        scene.lightingEnvironment.intensity = 1.2
        applyBackdrop()
    }

    private func applyBackdrop() {
        scene.background.contents = backdrop.image()
        scene.lightingEnvironment.contents = backdrop.image()
    }

    /// 转动角色（拖动手势）。
    func spin(by delta: Float) { pedestal.simdEulerAngles.y += delta }
    func resetSpin() { pedestal.simdEulerAngles.y = 0 }

    /// 镜头对准某个槽位（换发型时拉近脸）。
    func focus(_ slot: Slot?) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.45
        let target: (SIMD3<Float>, SIMD3<Float>)
        switch slot {
        case .hair, .hat, .face: target = (SIMD3(0, 1.75, 1.9), SIMD3(0, 1.68, 0))
        case .shoes: target = (SIMD3(0, 0.6, 2.4), SIMD3(0, 0.25, 0))
        case .top, .outer, .accessory: target = (SIMD3(0, 1.4, 3.0), SIMD3(0, 1.3, 0))
        case .bottom: target = (SIMD3(0, 0.9, 3.0), SIMD3(0, 0.75, 0))
        default: target = (SIMD3(0, 1.05, 4.6), SIMD3(0, 0.95, 0))
        }
        cameraNode.simdPosition = target.0
        cameraNode.simdLook(at: target.1)
        SCNTransaction.commit()
    }

    // MARK: 角色

    func rebuild(choice: AvatarChoice, outfit: Outfit, catalog: Catalog) async {
        let new: Avatar
        if let path = choice.importedModel {
            loadingAvatar = true
            defer { loadingAvatar = false }
            do {
                let scene = try await ModelLoader.load(URL.documentsDirectory.appending(path: path))
                guard let a = Avatar(imported: scene) else {
                    avatarError = "模型里没有找到可识别的人形骨骼（需要 Mixamo / VRM / Blender 命名的骨骼），已换回默认身体。"
                    new = Avatar(preset: choice.preset, skin: choice.skin)
                    replace(with: new)
                    await dress(outfit, catalog: catalog)
                    return
                }
                new = a
            } catch {
                avatarError = "角色模型打不开：\(error.localizedDescription)"
                new = Avatar(preset: choice.preset, skin: choice.skin)
            }
        } else {
            new = Avatar(preset: choice.preset, skin: choice.skin)
        }
        replace(with: new)
        await dress(outfit, catalog: catalog)
    }

    private func replace(with new: Avatar) {
        avatar.root.removeFromParentNode()
        avatar = new
        pedestal.addChildNode(new.root)
    }

    func dress(_ outfit: Outfit, catalog: Catalog) async {
        let needed = outfit.items.values.compactMap { catalog.item($0.itemID) }.filter { $0.imported != nil }
        await ImportedItems.preload(needed)
        avatar.dress(outfit, catalog: catalog)
    }

    // MARK: 动作

    func play(_ move: MAMove?, loop: Bool = true) {
        guard let move else {
            player = nil
            avatar.pose(MoonRig.relaxed)
            return
        }
        player = MoveEvaluator(move, stance: MoonRig.relaxed, juice: false)
        playStart = CACurrentMediaTime()
        loops = loop
    }

    @ObservationIgnored private var loops = true

    /// 每帧调用（SCNView 渲染回调）。
    func tick(_ time: TimeInterval) {
        guard let p = player else { return }
        var t = CACurrentMediaTime() - playStart
        let d = max(0.1, p.totalDuration)
        if loops { t = t.truncatingRemainder(dividingBy: d + 0.6) }
        avatar.pose(p.sample(at: min(t, d)))
    }

    var isPlaying: Bool { player != nil }

    /// 当前画面截图（拍照页）。
    func snapshot() -> UIImage? { view?.snapshot() }

    /// 静态 pose：取动作某一帧（拍照 pose）。
    func hold(_ move: MAMove, at fraction: Double) {
        player = nil
        let p = MoveEvaluator(move, stance: MoonRig.relaxed, juice: false)
        avatar.pose(p.sample(at: p.totalDuration * fraction))
    }
}

/// SwiftUI 里的 SCNView。
struct StageView: UIViewRepresentable {
    let stage: Stage
    var allowsSpin = true

    func makeCoordinator() -> Coordinator { Coordinator(stage: stage) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = stage.scene
        v.pointOfView = stage.cameraNode
        v.antialiasingMode = .multisampling4X
        v.backgroundColor = .clear
        v.rendersContinuously = true
        v.delegate = context.coordinator
        v.isPlaying = true
        if allowsSpin {
            let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
            v.addGestureRecognizer(pan)
            let dbl = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.reset))
            dbl.numberOfTapsRequired = 2
            v.addGestureRecognizer(dbl)
        }
        context.coordinator.view = v
        stage.view = v
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        stage.view = v
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        let stage: Stage
        weak var view: SCNView?
        init(stage: Stage) { self.stage = stage }

        nonisolated func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
            DispatchQueue.main.async { [stage] in
                MainActor.assumeIsolated { stage.tick(time) }
            }
        }

        @MainActor @objc func pan(_ g: UIPanGestureRecognizer) {
            let dx = Float(g.translation(in: g.view).x)
            g.setTranslation(.zero, in: g.view)
            stage.spin(by: dx * 0.01)
        }

        @MainActor @objc func reset() { stage.resetSpin() }
    }
}
