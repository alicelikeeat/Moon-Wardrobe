import SceneKit
import UIKit
import simd

/// Moon Rig：Moon Action / Moon Studio / Moon Wardrobe 共用的人形骨架。
/// root → body（悬浮 0.28 m）→ hips（0.95 m）→ 10 个关节；面朝 +Z，左侧 +X。
/// 衣服挂在这些骨骼上；导入的人形模型通过 RigBinding 跟随这套骨架的姿势。
@MainActor
final class MoonRig {
    static let hover: Float = 0.28

    let root = SCNNode()
    let body = SCNNode()
    let hips = SCNNode()
    private(set) var joints: [MAJoint: SCNNode] = [:]
    let handL = SCNNode()
    let handR = SCNNode()
    let footL = SCNNode()
    let footR = SCNNode()
    let headTop = SCNNode()

    init() {
        root.name = "MoonRig"
        root.addChildNode(body)
        body.simdPosition = SIMD3(0, MoonRig.hover, 0)
        hips.simdPosition = SIMD3(0, 0.95, 0)
        hips.name = "hips"
        body.addChildNode(hips)
        func j(_ joint: MAJoint, _ parent: SCNNode, _ p: SIMD3<Float>) -> SCNNode {
            let n = SCNNode()
            n.name = joint.rawValue
            n.simdPosition = p
            parent.addChildNode(n)
            joints[joint] = n
            return n
        }
        let spine = j(.spine, hips, SIMD3(0, 0.07, 0))
        let head = j(.head, spine, SIMD3(0, 0.74, 0.01))
        let shL = j(.shoulderL, spine, SIMD3(0.27, 0.47, 0))
        let elL = j(.elbowL, shL, SIMD3(0, -0.3, 0))
        let shR = j(.shoulderR, spine, SIMD3(-0.27, 0.47, 0))
        let elR = j(.elbowR, shR, SIMD3(0, -0.3, 0))
        let hpL = j(.hipL, hips, SIMD3(0.1, -0.05, 0))
        let knL = j(.kneeL, hpL, SIMD3(0, -0.44, 0))
        let hpR = j(.hipR, hips, SIMD3(-0.1, -0.05, 0))
        let knR = j(.kneeR, hpR, SIMD3(0, -0.44, 0))
        handL.simdPosition = SIMD3(0, -0.32, 0.01); elL.addChildNode(handL)
        handR.simdPosition = SIMD3(0, -0.32, 0.01); elR.addChildNode(handR)
        footL.simdPosition = SIMD3(0, -0.44, 0); knL.addChildNode(footL)
        footR.simdPosition = SIMD3(0, -0.44, 0); knR.addChildNode(footR)
        headTop.simdPosition = SIMD3(0, 0.3, 0); head.addChildNode(headTop)
        apply(pose: Self.relaxed)
    }

    /// 自然站姿（换装展示用，比格斗架势放松）。
    static let relaxed: [MAJoint: SIMD3<Float>] = [
        .spine: [0, 0, 0], .head: [0.02, 0, 0],
        .shoulderL: [0.05, 0, 0.12], .elbowL: [-0.12, 0, 0],
        .shoulderR: [0.05, 0, -0.12], .elbowR: [-0.12, 0, 0],
        .hipL: [0, 0, 0.03], .kneeL: [0, 0, 0],
        .hipR: [0, 0, -0.03], .kneeR: [0, 0, 0],
    ]

    func apply(pose: [MAJoint: SIMD3<Float>], body offset: SIMD3<Float> = .zero, rot: SIMD3<Float> = .zero) {
        for (j, n) in joints { if let v = pose[j] { n.simdEulerAngles = v } }
        body.simdPosition = SIMD3(0, MoonRig.hover, 0) + offset
        body.simdEulerAngles = rot
    }

    func apply(_ s: MoveEvaluator.Sample) { apply(pose: s.pose, body: s.body, rot: s.rot) }

    /// 挂点：衣服按挂点挂到骨骼上。
    func node(for socket: Socket) -> SCNNode {
        switch socket {
        case .hips: return hips
        case .spine: return joints[.spine]!
        case .head: return joints[.head]!
        case .upperArmL: return joints[.shoulderL]!
        case .lowerArmL: return joints[.elbowL]!
        case .upperArmR: return joints[.shoulderR]!
        case .lowerArmR: return joints[.elbowR]!
        case .thighL: return joints[.hipL]!
        case .shinL: return joints[.kneeL]!
        case .thighR: return joints[.hipR]!
        case .shinR: return joints[.kneeR]!
        case .handL: return handL
        case .handR: return handR
        case .footL: return footL
        case .footR: return footR
        }
    }
}

/// 衣服可挂的位置（Moon Rig 骨骼）。
enum Socket: String, CaseIterable, Codable, Identifiable {
    case hips, spine, head, upperArmL, lowerArmL, upperArmR, lowerArmR, thighL, shinL, thighR, shinR, handL, handR, footL, footR
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hips: return "骨盆"
        case .spine: return "躯干"
        case .head: return "头"
        case .upperArmL: return "左上臂"
        case .lowerArmL: return "左前臂"
        case .upperArmR: return "右上臂"
        case .lowerArmR: return "右前臂"
        case .thighL: return "左大腿"
        case .shinL: return "左小腿"
        case .thighR: return "右大腿"
        case .shinR: return "右小腿"
        case .handL: return "左手"
        case .handR: return "右手"
        case .footL: return "左脚"
        case .footR: return "右脚"
        }
    }
    var mirrored: Socket {
        switch self {
        case .upperArmL: return .upperArmR
        case .upperArmR: return .upperArmL
        case .lowerArmL: return .lowerArmR
        case .lowerArmR: return .lowerArmL
        case .thighL: return .thighR
        case .thighR: return .thighL
        case .shinL: return .shinR
        case .shinR: return .shinL
        case .handL: return .handR
        case .handR: return .handL
        case .footL: return .footR
        case .footR: return .footL
        default: return self
        }
    }
}

/// 把导入的人形模型（Mixamo / AccuRIG / VRM / Blender .L/.R / Tripo）绑定到 Moon Rig：
/// 每帧把 Moon Rig 的关节旋转复制到模型骨骼上（与 Moon Action Retargeter 相同的算法和命名表）。
@MainActor
final class RigBinding {
    private struct Link {
        let joint: MAJoint
        let bone: SCNNode
        let bind: simd_quatf
        let correction: simd_quatf
    }

    let container: SCNNode
    private var links: [Link] = []
    private(set) var bones: [String: SCNNode] = [:]
    var mappedCount: Int { links.count }
    var isValid: Bool { links.count >= 6 }

    static let names: [String: [String]] = [
        "spine": ["spine1", "spine01", "spine2", "chest", "spine", "upperchest", "ccbasespine01"],
        "neck": ["neck", "neck1", "ccbaseneck"],
        "head": ["head", "ccbasehead"],
        "shoulderL": ["leftarm", "leftupperarm", "upperarml", "upperarmleft", "luparm", "lupperarm", "ccbaselupperarm", "arml"],
        "elbowL": ["leftforearm", "leftlowerarm", "forearml", "lowerarml", "lforearm", "ccbaselforearm"],
        "handL": ["lefthand", "handl", "lhand", "ccbaselhand"],
        "shoulderR": ["rightarm", "rightupperarm", "upperarmr", "upperarmright", "ruparm", "rupperarm", "ccbaserupperarm", "armr"],
        "elbowR": ["rightforearm", "rightlowerarm", "forearmr", "lowerarmr", "rforearm", "ccbaserforearm"],
        "handR": ["righthand", "handr", "rhand", "ccbaserhand"],
        "hipL": ["leftupleg", "leftupperleg", "thighl", "upperlegl", "lthigh", "leftthigh", "ccbaselthigh"],
        "kneeL": ["leftleg", "leftlowerleg", "calfl", "lowerlegl", "shinl", "lcalf", "leftshin", "ccbaselcalf"],
        "footL": ["leftfoot", "footl", "lfoot", "ccbaselfoot"],
        "hipR": ["rightupleg", "rightupperleg", "thighr", "upperlegr", "rthigh", "rightthigh", "ccbaserthigh"],
        "kneeR": ["rightleg", "rightlowerleg", "calfr", "lowerlegr", "shinr", "rcalf", "rightshin", "ccbasercalf"],
        "footR": ["rightfoot", "footr", "rfoot", "ccbaserfoot"],
        "hips": ["hips", "pelvis", "hip", "ccbasehip", "root"],
    ]

    static func normalize(_ s: String) -> String {
        var n = s
        if let r = n.range(of: ":", options: .backwards) { n = String(n[r.upperBound...]) }
        if let r = n.range(of: "|", options: .backwards) { n = String(n[r.upperBound...]) }
        n = n.lowercased().replacingOccurrences(of: "mixamorig", with: "")
        return n.filter { $0.isLetter || $0.isNumber }
    }

    init(container: SCNNode) {
        self.container = container
        var byName: [String: SCNNode] = [:]
        container.enumerateHierarchy { n, _ in
            guard let name = n.name, n.geometry == nil else { return }
            let k = RigBinding.normalize(name)
            if byName[k] == nil { byName[k] = n }
        }
        func find(_ key: String) -> SCNNode? {
            for cand in RigBinding.names[key] ?? [] { if let n = byName[cand] { return n } }
            return nil
        }
        for key in RigBinding.names.keys { if let n = find(key) { bones[key] = n } }
        let down = SIMD3<Float>(0, -1, 0), up = SIMD3<Float>(0, 1, 0)
        let pairs: [(MAJoint, String, String?, SIMD3<Float>?)] = [
            (.spine, "spine", "neck", up), (.head, "head", nil, nil),
            (.shoulderL, "shoulderL", "elbowL", down), (.elbowL, "elbowL", "handL", down),
            (.shoulderR, "shoulderR", "elbowR", down), (.elbowR, "elbowR", "handR", down),
            (.hipL, "hipL", "kneeL", down), (.kneeL, "kneeL", "footL", down),
            (.hipR, "hipR", "kneeR", down), (.kneeR, "kneeR", "footR", down),
        ]
        for (joint, key, childKey, rest) in pairs {
            guard let bone = find(key) else { continue }
            let bind = RigBinding.orientation(of: bone, in: container)
            var corr = simd_quatf(angle: 0, axis: [0, 1, 0])
            if let rest, let ck = childKey, let child = find(ck) ?? (key == "spine" ? find("head") : nil) {
                let d = child.simdConvertPosition(.zero, to: container) - bone.simdConvertPosition(.zero, to: container)
                if simd_length(d) > 1e-4 { corr = simd_quatf(from: simd_normalize(d), to: rest) }
            }
            links.append(Link(joint: joint, bone: bone, bind: bind, correction: corr))
        }
    }

    private static func orientation(of n: SCNNode, in c: SCNNode) -> simd_quatf {
        let m = n.simdConvertTransform(matrix_identity_float4x4, to: c)
        let x = simd_normalize(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z))
        let y = simd_normalize(SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z))
        let z = simd_normalize(SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        return simd_quatf(simd_float3x3(x, y, z))
    }

    /// 把 Moon Rig 的当前姿势（相对 reference）复制到导入模型的骨骼上。
    /// 调用前应先把 rig 设为站姿对应的「绑定姿态」：关节相对旋转为 0 时模型保持原样。
    func sync(rig: MoonRig, reference: SCNNode) {
        let refInv = reference.simdWorldOrientation.inverse
        let cInv = container.simdWorldOrientation.inverse
        for l in links {
            guard let j = rig.joints[l.joint], let parent = l.bone.parent else { continue }
            let delta = refInv * j.simdWorldOrientation
            let desired = delta * l.correction * l.bind
            let parentOri = cInv * parent.simdWorldOrientation
            l.bone.simdOrientation = parentOri.inverse * desired
        }
    }
}

/// 从骨架量出的身体尺寸：程序化衣服按这些尺寸生成，导入的模型也能穿。
struct RigMetrics: Codable, Equatable {
    var upperArm: Float = 0.30
    var lowerArm: Float = 0.32
    var thigh: Float = 0.44
    var shin: Float = 0.44
    var shoulderWidth: Float = 0.54
    var hipWidth: Float = 0.20
    var torso: Float = 0.54          // 躯干关节 → 肩线
    var headSize: Float = 0.26
    /// 身体粗细（1 = 标准）
    var girth: Float = 1

    static let standard = RigMetrics()

    /// 根据导入模型的骨骼位置量出尺寸（缺的部位用标准值）。
    @MainActor static func measure(_ binding: RigBinding, scale: Float) -> RigMetrics {
        var m = RigMetrics()
        func p(_ k: String) -> SIMD3<Float>? { binding.bones[k].map { $0.simdWorldPosition / max(scale, 1e-4) } }
        func d(_ a: String, _ b: String) -> Float? { guard let x = p(a), let y = p(b) else { return nil }; return simd_distance(x, y) }
        if let v = d("shoulderL", "elbowL") { m.upperArm = v }
        if let v = d("elbowL", "handL") { m.lowerArm = v }
        if let v = d("hipL", "kneeL") { m.thigh = v }
        if let v = d("kneeL", "footL") { m.shin = v }
        if let v = d("shoulderL", "shoulderR") { m.shoulderWidth = v }
        if let v = d("hipL", "hipR") { m.hipWidth = v }
        if let v = d("spine", "neck") { m.torso = v }
        return m
    }
}
