import SceneKit
import UIKit
import simd

/// 程序化身体：圆润的胶囊体 + 头部五官，按 RigMetrics 生成，挂在 Moon Rig 骨骼上。
@MainActor
enum BodyBuilder {
    static func skinMaterial(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = 0.62
        m.metalness.contents = 0.0
        return m
    }

    /// 从关节出发沿局部 −Y 的一段（上粗下细）。
    static func segment(length: Float, top: Float, bottom: Float, material: SCNMaterial) -> SCNNode {
        let cone = SCNCone(topRadius: CGFloat(top), bottomRadius: CGFloat(bottom), height: CGFloat(length))
        cone.radialSegmentCount = 24
        cone.firstMaterial = material
        let n = SCNNode(geometry: cone)
        n.simdPosition = SIMD3(0, -length / 2, 0)
        let group = SCNNode()
        group.addChildNode(n)
        for (y, r) in [(Float(0), top), (-length, bottom)] {
            let cap = SCNSphere(radius: CGFloat(r))
            cap.segmentCount = 20
            cap.firstMaterial = material
            let c = SCNNode(geometry: cap)
            c.simdPosition = SIMD3(0, y, 0)
            group.addChildNode(c)
        }
        return group
    }

    static func build(on rig: MoonRig, metrics m: RigMetrics, skin: UIColor) {
        let mat = skinMaterial(skin)
        let g = m.girth
        let j = rig.joints

        // 躯干：胸腔 + 腰，压扁成椭圆截面
        let chest = SCNCapsule(capRadius: CGFloat(0.15 * g), height: CGFloat(m.torso * 0.75))
        chest.firstMaterial = mat
        let chestNode = SCNNode(geometry: chest)
        chestNode.simdPosition = SIMD3(0, m.torso * 0.55, 0)
        chestNode.simdScale = SIMD3(m.shoulderWidth / 0.38, 1, 0.68)
        j[.spine]!.addChildNode(chestNode)
        let waist = SCNCapsule(capRadius: CGFloat(0.13 * g), height: CGFloat(m.torso * 0.6))
        waist.firstMaterial = mat
        let waistNode = SCNNode(geometry: waist)
        waistNode.simdPosition = SIMD3(0, m.torso * 0.18, 0)
        waistNode.simdScale = SIMD3(1.15, 1, 0.72)
        j[.spine]!.addChildNode(waistNode)
        // 骨盆
        let pelvis = SCNCapsule(capRadius: CGFloat(0.14 * g), height: 0.3)
        pelvis.firstMaterial = mat
        let pelvisNode = SCNNode(geometry: pelvis)
        pelvisNode.simdEulerAngles = SIMD3(0, 0, .pi / 2)
        pelvisNode.simdPosition = SIMD3(0, -0.04, 0)
        pelvisNode.simdScale = SIMD3(1, max(1, m.hipWidth / 0.2), 0.75)
        rig.hips.addChildNode(pelvisNode)
        // 颈 + 头
        let neck = segment(length: 0.16, top: 0.045 * g, bottom: 0.05 * g, material: mat)
        neck.simdPosition = SIMD3(0, 0.02, 0)
        j[.head]!.addChildNode(neck)
        rig.joints[.head]!.addChildNode(head(size: m.headSize, skin: mat))

        // 四肢
        j[.shoulderL]!.addChildNode(segment(length: m.upperArm, top: 0.055 * g, bottom: 0.045 * g, material: mat))
        j[.shoulderR]!.addChildNode(segment(length: m.upperArm, top: 0.055 * g, bottom: 0.045 * g, material: mat))
        j[.elbowL]!.addChildNode(segment(length: m.lowerArm, top: 0.044 * g, bottom: 0.034 * g, material: mat))
        j[.elbowR]!.addChildNode(segment(length: m.lowerArm, top: 0.044 * g, bottom: 0.034 * g, material: mat))
        j[.hipL]!.addChildNode(segment(length: m.thigh, top: 0.085 * g, bottom: 0.058 * g, material: mat))
        j[.hipR]!.addChildNode(segment(length: m.thigh, top: 0.085 * g, bottom: 0.058 * g, material: mat))
        j[.kneeL]!.addChildNode(segment(length: m.shin, top: 0.056 * g, bottom: 0.038 * g, material: mat))
        j[.kneeR]!.addChildNode(segment(length: m.shin, top: 0.056 * g, bottom: 0.038 * g, material: mat))
        for hand in [rig.handL, rig.handR] {
            let h = SCNSphere(radius: CGFloat(0.045 * g))
            h.firstMaterial = mat
            let n = SCNNode(geometry: h)
            n.simdScale = SIMD3(0.8, 1.3, 0.55)
            n.simdPosition = SIMD3(0, -0.03, 0)
            hand.addChildNode(n)
        }
        for foot in [rig.footL, rig.footR] {
            let f = SCNBox(width: 0.08, height: 0.06, length: 0.2, chamferRadius: 0.03)
            f.firstMaterial = mat
            let n = SCNNode(geometry: f)
            n.simdPosition = SIMD3(0, -0.02, 0.05)
            foot.addChildNode(n)
        }
    }

    static func head(size: Float, skin: SCNMaterial) -> SCNNode {
        let group = SCNNode()
        group.name = "headShape"
        let skull = SCNSphere(radius: CGFloat(size / 2))
        skull.segmentCount = 40
        skull.firstMaterial = skin
        let s = SCNNode(geometry: skull)
        s.simdPosition = SIMD3(0, size * 0.55, 0)
        s.simdScale = SIMD3(0.92, 1.05, 0.98)
        group.addChildNode(s)
        // 眼睛
        let white = SCNMaterial(); white.diffuse.contents = UIColor.white; white.lightingModel = .lambert
        let iris = SCNMaterial(); iris.diffuse.contents = UIColor(hex: 0x3A2A22); iris.lightingModel = .lambert
        for side: Float in [1, -1] {
            let eye = SCNSphere(radius: CGFloat(size * 0.075))
            eye.firstMaterial = white
            let e = SCNNode(geometry: eye)
            e.simdPosition = SIMD3(side * size * 0.17, size * 0.56, size * 0.42)
            e.simdScale = SIMD3(1, 1.15, 0.5)
            group.addChildNode(e)
            let pupil = SCNSphere(radius: CGFloat(size * 0.05))
            pupil.firstMaterial = iris
            let p = SCNNode(geometry: pupil)
            p.simdPosition = e.simdPosition + SIMD3(0, -size * 0.005, size * 0.035)
            p.simdScale = SIMD3(1, 1.2, 0.4)
            group.addChildNode(p)
        }
        // 嘴
        let lip = SCNMaterial(); lip.diffuse.contents = UIColor(hex: 0xC8676A); lip.lightingModel = .lambert
        let mouth = SCNCapsule(capRadius: CGFloat(size * 0.018), height: CGFloat(size * 0.14))
        mouth.firstMaterial = lip
        let mn = SCNNode(geometry: mouth)
        mn.simdEulerAngles = SIMD3(0, 0, .pi / 2)
        mn.simdPosition = SIMD3(0, size * 0.34, size * 0.45)
        group.addChildNode(mn)
        return group
    }
}
