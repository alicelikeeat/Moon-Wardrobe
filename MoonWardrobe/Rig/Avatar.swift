import SceneKit
import UIKit
import simd

/// 体型预设。
enum BodyPreset: String, CaseIterable, Codable, Identifiable {
    case slim, standard, athletic, petite
    var id: String { rawValue }
    var title: String {
        switch self {
        case .slim: return "纤细"
        case .standard: return "标准"
        case .athletic: return "健美"
        case .petite: return "娇小"
        }
    }
    var metrics: RigMetrics {
        var m = RigMetrics.standard
        switch self {
        case .slim: m.girth = 0.85
        case .standard: break
        case .athletic: m.girth = 1.15; m.shoulderWidth = 0.6
        case .petite:
            m.girth = 0.92; m.upperArm = 0.26; m.lowerArm = 0.27; m.thigh = 0.38; m.shin = 0.38; m.torso = 0.46
            m.shoulderWidth = 0.48; m.headSize = 0.28
        }
        return m
    }
}

/// 皮肤色板。
enum SkinTone: String, CaseIterable, Codable, Identifiable {
    case porcelain, light, warm, tan, brown, deep
    var id: String { rawValue }
    var color: UIColor {
        switch self {
        case .porcelain: return UIColor(hex: 0xF6DCCB)
        case .light: return UIColor(hex: 0xF1C7A1)
        case .warm: return UIColor(hex: 0xE0AC82)
        case .tan: return UIColor(hex: 0xC68A5E)
        case .brown: return UIColor(hex: 0x8D5A3B)
        case .deep: return UIColor(hex: 0x5C3A28)
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// 一个可换装的角色：Moon Rig 骨架 + 身体外观（程序化身体，或导入的任意人形模型）+ 身上的衣服。
@MainActor
final class Avatar {
    let rig = MoonRig()
    let root = SCNNode()
    private(set) var metrics: RigMetrics
    private(set) var binding: RigBinding?
    private let bodyVisual = SCNNode()
    private var worn: [Slot: [SCNNode]] = [:]

    var isImported: Bool { binding != nil }

    /// 程序化身体。
    init(preset: BodyPreset, skin: SkinTone) {
        metrics = preset.metrics
        root.addChildNode(rig.root)
        rig.root.addChildNode(bodyVisual)
        fitRig(hipsHeight: metrics.thigh + metrics.shin + 0.07)
        BodyBuilder.build(on: rig, metrics: metrics, skin: skin.color)
        pose(MoonRig.relaxed)
    }

    /// 导入的人形模型（GLB / FBX / Tripo …）。没有可识别的骨骼时返回 nil。
    init?(imported scene: SCNScene, height: Float = 1.75) {
        let holder = ModelLoader.container(from: scene, height: height)
        let container = holder.childNodes.first ?? holder
        let binding = RigBinding(container: container)
        guard binding.isValid else { return nil }
        self.binding = binding
        root.addChildNode(rig.root)
        root.addChildNode(holder)
        // 用模型骨骼的长度重新搭 Moon Rig，让衣服贴合这个身体
        var m = RigMetrics.measure(binding, scale: 1)
        m.girth = 0.95
        metrics = m
        let hipsY = (binding.bones["hipL"].map { $0.simdWorldPosition.y } ?? (m.thigh + m.shin))
        fitRig(hipsHeight: hipsY + 0.05)
        pose(MoonRig.relaxed)
    }

    /// 按尺寸调整 Moon Rig 的关节位置（各骨骼沿静止方向）。
    private func fitRig(hipsHeight: Float) {
        let m = metrics
        rig.body.simdPosition = SIMD3(0, MoonRig.hover, 0)
        rig.hips.simdPosition = SIMD3(0, max(0.3, hipsHeight - MoonRig.hover), 0)
        let j = rig.joints
        j[.spine]!.simdPosition = SIMD3(0, 0.07, 0)
        j[.head]!.simdPosition = SIMD3(0, m.torso + 0.2, 0.01)
        j[.shoulderL]!.simdPosition = SIMD3(m.shoulderWidth / 2, m.torso - 0.07, 0)
        j[.shoulderR]!.simdPosition = SIMD3(-m.shoulderWidth / 2, m.torso - 0.07, 0)
        j[.elbowL]!.simdPosition = SIMD3(0, -m.upperArm, 0)
        j[.elbowR]!.simdPosition = SIMD3(0, -m.upperArm, 0)
        rig.handL.simdPosition = SIMD3(0, -m.lowerArm, 0.01)
        rig.handR.simdPosition = SIMD3(0, -m.lowerArm, 0.01)
        j[.hipL]!.simdPosition = SIMD3(m.hipWidth / 2, -0.05, 0)
        j[.hipR]!.simdPosition = SIMD3(-m.hipWidth / 2, -0.05, 0)
        j[.kneeL]!.simdPosition = SIMD3(0, -m.thigh, 0)
        j[.kneeR]!.simdPosition = SIMD3(0, -m.thigh, 0)
        rig.footL.simdPosition = SIMD3(0, -m.shin, 0)
        rig.footR.simdPosition = SIMD3(0, -m.shin, 0)
        rig.headTop.simdPosition = SIMD3(0, m.headSize * 1.15, 0)
    }

    func pose(_ pose: [MAJoint: SIMD3<Float>], body: SIMD3<Float> = .zero, rot: SIMD3<Float> = .zero) {
        rig.apply(pose: pose, body: body, rot: rot)
        binding?.sync(rig: rig, reference: rig.root)
    }

    func pose(_ s: MoveEvaluator.Sample) { pose(s.pose, body: s.body, rot: s.rot) }

    // MARK: 穿衣

    /// 穿上一件衣服（替换同一槽位）。
    func wear(_ item: ItemDef, variant: Int) {
        takeOff(item.slot)
        let palette = item.palette(variant)
        var nodes: [SCNNode] = []
        for piece in ItemFactory.pieces(for: item, palette: palette, metrics: metrics) {
            piece.node.name = "wear:\(item.slot.rawValue)"
            rig.node(for: piece.socket).addChildNode(piece.node)
            nodes.append(piece.node)
        }
        worn[item.slot] = nodes
    }

    func takeOff(_ slot: Slot) {
        worn[slot]?.forEach { $0.removeFromParentNode() }
        worn[slot] = nil
    }

    func wearing(_ slot: Slot) -> Bool { !(worn[slot]?.isEmpty ?? true) }

    /// 应用整套搭配。
    func dress(_ outfit: Outfit, catalog: Catalog) {
        for slot in Slot.allCases {
            if let sel = outfit.items[slot], let item = catalog.item(sel.itemID) {
                wear(item, variant: sel.variant)
            } else {
                takeOff(slot)
            }
        }
    }

    /// 当前所有衣服节点数（测试 / 性能统计）。
    var wornPieceCount: Int { worn.values.reduce(0) { $0 + $1.count } }
}
