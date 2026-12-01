import Metal
import SceneKit
import UIKit

/// 单品缩略图：把单品穿在一个半透明人台上，离屏渲染并缓存。
@MainActor
enum Thumbnails {
    private static var cache: [String: UIImage] = [:]
    private static let scene = SCNScene()
    private static let camera = SCNNode()
    private static var renderer: SCNRenderer?
    private static let mannequin: Avatar = {
        let a = Avatar(preset: .standard, skin: .porcelain)
        a.root.enumerateHierarchy { n, _ in
            n.geometry?.materials.forEach { $0.transparency = 0.18; $0.blendMode = .alpha; $0.writesToDepthBuffer = false }
        }
        return a
    }()

    private static func setup() -> SCNRenderer? {
        if let renderer { return renderer }
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let r = SCNRenderer(device: device, options: nil)
        r.scene = scene
        r.autoenablesDefaultLighting = true
        let cam = SCNCamera()
        cam.fieldOfView = 30
        cam.zNear = 0.02
        camera.camera = cam
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(mannequin.root)
        let amb = SCNNode()
        amb.light = SCNLight()
        amb.light!.type = .ambient
        amb.light!.intensity = 600
        scene.rootNode.addChildNode(amb)
        scene.background.contents = UIColor.clear
        r.pointOfView = camera
        renderer = r
        return r
    }

    static func image(for item: ItemDef, variant: Int) async -> UIImage? {
        let key = "\(item.id)#\(variant)"
        if let img = cache[key] { return img }
        if let p = item.imported { try? await ImportedItems.preload(p) }
        guard let r = setup() else { return nil }
        for s in Slot.allCases { mannequin.takeOff(s) }
        mannequin.wear(item, variant: variant)
        // 构图：按单品实际包围盒
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var hi = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        mannequin.root.enumerateHierarchy { n, _ in
            guard n.geometry != nil, Self.isWorn(n) else { return }
            let (a, b) = n.boundingBox
            for i in 0..<8 {
                let p = SIMD3<Float>(Float(i & 1 == 0 ? a.x : b.x), Float(i & 2 == 0 ? a.y : b.y), Float(i & 4 == 0 ? a.z : b.z))
                let w = n.simdConvertPosition(p, to: nil)
                lo = simd_min(lo, w)
                hi = simd_max(hi, w)
            }
        }
        if lo.x > hi.x { lo = [-0.3, 0.8, -0.3]; hi = [0.3, 1.6, 0.3] }
        let center = (lo + hi) / 2
        let radius = max(0.08, simd_length(hi - lo) / 2)
        let dist = radius / tan(15 * Float.pi / 180) * 1.05
        let dir = simd_normalize(SIMD3<Float>(0.35, 0.2, 1))
        camera.simdPosition = center + dir * dist
        camera.simdLook(at: center)
        let img = r.snapshot(atTime: 0, with: CGSize(width: 168, height: 168), antialiasingMode: .multisampling4X)
        mannequin.takeOff(item.slot)
        cache[key] = img
        return img
    }

    private static func isWorn(_ n: SCNNode) -> Bool {
        var p: SCNNode? = n
        while let c = p {
            if c.name?.hasPrefix("wear:") == true { return true }
            p = c.parent
        }
        return false
    }

    static func clear() { cache.removeAll() }
}
