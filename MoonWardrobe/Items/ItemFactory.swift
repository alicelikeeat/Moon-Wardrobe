import SceneKit
import UIKit
import simd

/// 衣服的一块：挂在某个骨骼挂点上。
struct ItemPiece {
    let socket: Socket
    let node: SCNNode
}

/// 内置单品的程序化生成（全部原创造型，由基本几何体组合，按身体尺寸自适应）。
@MainActor
enum ItemFactory {
    typealias Builder = (_ p: ItemPalette, _ m: RigMetrics) -> [ItemPiece]

    static func pieces(for item: ItemDef, palette: ItemPalette, metrics: RigMetrics) -> [ItemPiece] {
        if let placement = item.imported { return ImportedItems.pieces(placement) }
        guard let name = item.builder, let b = builders[name] else { return [] }
        return b(palette, metrics)
    }

    // MARK: 材质与基本形

    static func cloth(_ c: UIColor, rough: CGFloat = 0.8, metal: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = c
        m.roughness.contents = rough
        m.metalness.contents = metal
        return m
    }

    static func shiny(_ c: UIColor) -> SCNMaterial { cloth(c, rough: 0.3, metal: 0.8) }

    static func glass(_ c: UIColor, alpha: CGFloat) -> SCNMaterial {
        let m = cloth(c.withAlphaComponent(alpha), rough: 0.1)
        m.transparency = alpha
        m.blendMode = .alpha
        m.isDoubleSided = true
        return m
    }

    static func node(_ g: SCNGeometry, _ mat: SCNMaterial, at p: SIMD3<Float> = .zero, scale s: SIMD3<Float> = [1, 1, 1],
                     euler e: SIMD3<Float> = .zero) -> SCNNode {
        g.firstMaterial = mat
        let n = SCNNode(geometry: g)
        n.simdPosition = p
        n.simdScale = s
        n.simdEulerAngles = e
        return n
    }

    /// 沿骨骼（局部 −Y）的一段管子：从 a·L 到 b·L。
    static func tube(_ L: Float, _ a: Float, _ b: Float, r0: Float, r1: Float, _ mat: SCNMaterial) -> SCNNode {
        let len = max(0.01, (b - a) * L)
        let cone = SCNCone(topRadius: CGFloat(r0), bottomRadius: CGFloat(r1), height: CGFloat(len))
        cone.radialSegmentCount = 28
        return node(cone, mat, at: SIMD3(0, -(a * L + len / 2), 0))
    }

    static func group(_ nodes: [SCNNode]) -> SCNNode {
        let g = SCNNode()
        nodes.forEach(g.addChildNode)
        return g
    }

    /// 包住躯干的「衣身」（胸 + 腰），比身体略大。chestOnly 用于露腰款。
    static func shell(_ m: RigMetrics, _ mat: SCNMaterial, extra: Float = 0.014, chestOnly: Bool = false) -> SCNNode {
        let g = m.girth
        var parts: [SCNNode] = [
            node(SCNCapsule(capRadius: CGFloat(0.15 * g + extra), height: CGFloat(m.torso * 0.75 + extra)), mat,
                 at: SIMD3(0, m.torso * 0.55, 0), scale: SIMD3(m.shoulderWidth / 0.38, 1, 0.7)),
        ]
        if !chestOnly {
            parts.append(node(SCNCapsule(capRadius: CGFloat(0.13 * g + extra), height: CGFloat(m.torso * 0.62)), mat,
                              at: SIMD3(0, m.torso * 0.18, 0), scale: SIMD3(1.16, 1, 0.74)))
        }
        return group(parts)
    }

    static func sleeves(_ m: RigMetrics, _ mat: SCNMaterial, upper: Float, lower: Float = 0, cuff: SCNMaterial? = nil) -> [ItemPiece] {
        let g = m.girth
        var out: [ItemPiece] = []
        for (u, l) in [(Socket.upperArmL, Socket.lowerArmL), (.upperArmR, .lowerArmR)] {
            out.append(ItemPiece(socket: u, node: tube(m.upperArm, -0.05, upper, r0: 0.07 * g, r1: 0.06 * g, mat)))
            if lower > 0 {
                out.append(ItemPiece(socket: l, node: tube(m.lowerArm, 0, lower, r0: 0.056 * g, r1: 0.048 * g, mat)))
                if let cuff {
                    out.append(ItemPiece(socket: l, node: node(SCNTorus(ringRadius: CGFloat(0.05 * g), pipeRadius: 0.012), cuff,
                                                            at: SIMD3(0, -lower * m.lowerArm, 0))))
                }
            }
        }
        return out
    }

    static func legs(_ m: RigMetrics, _ mat: SCNMaterial, thigh: Float, shin: Float, flare: Float = 0) -> [ItemPiece] {
        let g = m.girth
        var out: [ItemPiece] = []
        for (t, s) in [(Socket.thighL, Socket.shinL), (.thighR, .shinR)] {
            out.append(ItemPiece(socket: t, node: tube(m.thigh, -0.02, thigh, r0: 0.098 * g, r1: 0.072 * g, mat)))
            if shin > 0 {
                out.append(ItemPiece(socket: s, node: tube(m.shin, -0.02, shin, r0: 0.07 * g, r1: (0.055 + flare) * g, mat)))
            }
        }
        return out
    }

    static func waistband(_ m: RigMetrics, _ mat: SCNMaterial, height: Float = 0.16) -> ItemPiece {
        let g = m.girth
        let w = max(0.15 * g, m.hipWidth / 2 + 0.07 * g)
        return ItemPiece(socket: .hips, node: node(SCNCone(topRadius: CGFloat(w * 0.92), bottomRadius: CGFloat(w * 1.02), height: CGFloat(height)), mat,
                                               at: SIMD3(0, 0.02, 0), scale: SIMD3(1.05, 1, 0.78)))
    }

    /// 裙子：从腰部向下展开的圆台。
    static func skirt(_ m: RigMetrics, _ mat: SCNMaterial, length: Float, flare: Float, top: Float = 0.06) -> ItemPiece {
        let g = m.girth
        let w = max(0.15 * g, m.hipWidth / 2 + 0.08 * g)
        let cone = SCNCone(topRadius: CGFloat(w), bottomRadius: CGFloat(w + flare), height: CGFloat(length))
        cone.radialSegmentCount = 36
        let n = node(cone, mat, at: SIMD3(0, top - length / 2, 0.01), scale: SIMD3(1.05, 1, 0.85))
        mat.isDoubleSided = true
        return ItemPiece(socket: .hips, node: n)
    }

    /// 平面翅膀 / 披风用的形状。
    static func wing(_ points: [CGPoint], depth: CGFloat, _ mat: SCNMaterial) -> SCNGeometry {
        let path = UIBezierPath()
        path.move(to: points[0])
        var i = 1
        while i + 1 < points.count {
            path.addQuadCurve(to: points[i + 1], controlPoint: points[i])
            i += 2
        }
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: depth)
        shape.chamferRadius = 0
        shape.firstMaterial = mat
        mat.isDoubleSided = true
        return shape
    }

    static func star(radius: CGFloat, depth: CGFloat, _ mat: SCNMaterial) -> SCNGeometry {
        let path = UIBezierPath()
        for i in 0..<10 {
            let r = i % 2 == 0 ? radius : radius * 0.45
            let a = CGFloat(i) * .pi / 5 - .pi / 2
            let p = CGPoint(x: r * cos(a), y: -r * sin(a))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.close()
        let s = SCNShape(path: path, extrusionDepth: depth)
        s.firstMaterial = mat
        return s
    }

    // MARK: 头部坐标（与 BodyBuilder.head 对应）

    /// 头部挂点上的头骨中心与半径。
    static func skull(_ m: RigMetrics) -> (center: SIMD3<Float>, r: Float) {
        (SIMD3(0, m.headSize * 0.55, 0), m.headSize / 2)
    }

    static func hairCap(_ m: RigMetrics, _ mat: SCNMaterial, volume: Float = 1) -> SCNNode {
        let (c, r) = skull(m)
        return node(SCNSphere(radius: CGFloat(r * 1.0 * volume)), mat, at: c + SIMD3(0, r * 0.14, -r * 0.2), scale: SIMD3(1.04, 1, 1.02))
    }

    static func fringe(_ m: RigMetrics, _ mat: SCNMaterial) -> [SCNNode] {
        let (c, r) = skull(m)
        return (-2...2).map { i in
            let x = Float(i) * r * 0.28
            return node(SCNCapsule(capRadius: CGFloat(r * 0.16), height: CGFloat(r * 0.6)), mat,
                        at: c + SIMD3(x, r * 0.55, r * 0.72), euler: SIMD3(0.6, 0, -Float(i) * 0.18))
        }
    }

    // MARK: 生成器表

    static let builders: [String: Builder] = [
        // 发型
        "hair.short": { p, m in
            let h = cloth(p.mainColor, rough: 0.55)
            return [ItemPiece(socket: .head, node: group([hairCap(m, h)] + fringe(m, h)))]
        },
        "hair.bob": { p, m in
            let h = cloth(p.mainColor, rough: 0.55)
            let (c, r) = skull(m)
            let sides = node(SCNCylinder(radius: CGFloat(r * 1.06), height: CGFloat(r * 1.0)), h, at: c + SIMD3(0, -r * 0.15, -r * 0.22),
                             scale: SIMD3(1.04, 1, 0.92))
            return [ItemPiece(socket: .head, node: group([hairCap(m, h), sides] + fringe(m, h)))]
        },
        "hair.long": { p, m in
            let h = cloth(p.mainColor, rough: 0.55)
            let (c, r) = skull(m)
            let back = node(SCNCapsule(capRadius: CGFloat(r * 0.95), height: CGFloat(r * 4.2)), h, at: c + SIMD3(0, -r * 1.5, -r * 0.45),
                            scale: SIMD3(1.05, 1, 0.38))
            return [ItemPiece(socket: .head, node: group([hairCap(m, h), back] + fringe(m, h)))]
        },
        "hair.ponytail": { p, m in
            let h = cloth(p.mainColor, rough: 0.55)
            let a = cloth(p.accentColor)
            let (c, r) = skull(m)
            let tie = node(SCNTorus(ringRadius: CGFloat(r * 0.22), pipeRadius: CGFloat(r * 0.07)), a, at: c + SIMD3(0, r * 0.55, -r * 0.95),
                           euler: SIMD3(1.2, 0, 0))
            let tail = node(SCNCapsule(capRadius: CGFloat(r * 0.3), height: CGFloat(r * 2.6)), h, at: c + SIMD3(0, -r * 0.4, -r * 1.25),
                            euler: SIMD3(-0.35, 0, 0))
            return [ItemPiece(socket: .head, node: group([hairCap(m, h), tie, tail] + fringe(m, h)))]
        },
        "hair.twintails": { p, m in
            let h = cloth(p.mainColor, rough: 0.55)
            let a = cloth(p.accentColor)
            let (c, r) = skull(m)
            var parts = [hairCap(m, h)] + fringe(m, h)
            for s: Float in [1, -1] {
                parts.append(node(SCNSphere(radius: CGFloat(r * 0.16)), a, at: c + SIMD3(s * r * 0.95, r * 0.35, -r * 0.2)))
                parts.append(node(SCNCapsule(capRadius: CGFloat(r * 0.26), height: CGFloat(r * 2.4)), h,
                                  at: c + SIMD3(s * r * 1.25, -r * 0.8, -r * 0.25), euler: SIMD3(0, 0, s * 0.25)))
            }
            return [ItemPiece(socket: .head, node: group(parts))]
        },
        "hair.bun": { p, m in
            let h = cloth(p.mainColor, rough: 0.55)
            let (c, r) = skull(m)
            let bun = node(SCNSphere(radius: CGFloat(r * 0.42)), h, at: c + SIMD3(0, r * 1.15, -r * 0.35))
            return [ItemPiece(socket: .head, node: group([hairCap(m, h), bun] + fringe(m, h)))]
        },
        "hair.spiky": { p, m in
            let h = cloth(p.mainColor, rough: 0.5)
            let (c, r) = skull(m)
            var parts = [hairCap(m, h)]
            for i in 0..<9 {
                let a = Float(i) / 9 * 2 * .pi
                let dir = SIMD3<Float>(sin(a) * 0.7, 0.75, cos(a) * 0.5 - 0.25)
                let q = simd_quatf(from: [0, 1, 0], to: simd_normalize(dir))
                let cone = node(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 0.3), height: CGFloat(r * 0.9)), h,
                                at: c + simd_normalize(dir) * r * 0.95)
                cone.simdOrientation = q
                parts.append(cone)
            }
            return [ItemPiece(socket: .head, node: group(parts))]
        },
        "hair.curly": { p, m in
            let h = cloth(p.mainColor, rough: 0.6)
            let (c, r) = skull(m)
            var parts: [SCNNode] = []
            for i in 0..<16 {
                let a = Float(i) / 16 * 2 * .pi
                let y = Float(i % 3) * 0.3 - 0.1
                let pos = SIMD3<Float>(sin(a) * r * 0.95, r * (0.4 + y), cos(a) * r * 0.85 - r * 0.25)
                if pos.z > r * 0.45 && pos.y < r * 0.75 { continue }   // 不挡脸
                parts.append(node(SCNSphere(radius: CGFloat(r * 0.36)), h, at: c + pos))
            }
            parts.append(hairCap(m, h, volume: 0.98))
            return [ItemPiece(socket: .head, node: group(parts))]
        },

        // 上衣
        "top.tee": { p, m in
            let c = cloth(p.mainColor)
            return [ItemPiece(socket: .spine, node: shell(m, c))] + sleeves(m, c, upper: 0.45)
        },
        "top.longsleeve": { p, m in
            let c = cloth(p.mainColor)
            return [ItemPiece(socket: .spine, node: shell(m, c))] + sleeves(m, c, upper: 1.02, lower: 0.92, cuff: cloth(p.accentColor))
        },
        "top.tank": { p, m in
            [ItemPiece(socket: .spine, node: shell(m, cloth(p.mainColor)))]
        },
        "top.crop": { p, m in
            let c = cloth(p.mainColor)
            return [ItemPiece(socket: .spine, node: shell(m, c, chestOnly: true))] + sleeves(m, c, upper: 0.35)
        },
        "top.hoodie": { p, m in
            let c = cloth(p.mainColor, rough: 0.9)
            let a = cloth(p.accentColor)
            let hood = node(SCNSphere(radius: CGFloat(m.headSize * 0.55)), c, at: SIMD3(0, m.torso + 0.02, -0.12), scale: SIMD3(1.1, 0.7, 0.8))
            let pocket = node(SCNBox(width: 0.24, height: 0.1, length: 0.04, chamferRadius: 0.02), a, at: SIMD3(0, m.torso * 0.2, 0.12 * m.girth))
            return [ItemPiece(socket: .spine, node: group([shell(m, c, extra: 0.03), hood, pocket]))] + sleeves(m, c, upper: 1.02, lower: 0.95, cuff: a)
        },
        "top.sailor": { p, m in
            let c = cloth(p.mainColor)
            let a = cloth(p.accentColor)
            let collar = node(SCNBox(width: CGFloat(m.shoulderWidth * 0.7), height: 0.16, length: 0.03, chamferRadius: 0.01), a,
                              at: SIMD3(0, m.torso * 0.85, -0.1), euler: SIMD3(-0.3, 0, 0))
            let bow = group([-1, 1].map { s in node(SCNSphere(radius: 0.035), a, at: SIMD3(Float(s) * 0.035, m.torso * 0.78, 0.13 * m.girth),
                                                     scale: SIMD3(1.4, 0.8, 0.6)) })
            return [ItemPiece(socket: .spine, node: group([shell(m, c), collar, bow]))] + sleeves(m, c, upper: 0.42)
        },
        "top.sweater": { p, m in
            let c = cloth(p.mainColor, rough: 0.95)
            let a = cloth(p.accentColor, rough: 0.95)
            let neck = node(SCNTorus(ringRadius: 0.07, pipeRadius: 0.03), a, at: SIMD3(0, m.torso + 0.04, 0))
            return [ItemPiece(socket: .spine, node: group([shell(m, c, extra: 0.035), neck]))] + sleeves(m, c, upper: 1.02, lower: 0.95, cuff: a)
        },
        "top.blouse": { p, m in
            let c = cloth(p.mainColor, rough: 0.55)
            let a = cloth(p.accentColor)
            var parts = [shell(m, c)]
            for s: Float in [1, -1] {
                parts.append(node(SCNBox(width: 0.08, height: 0.012, length: 0.06, chamferRadius: 0.004), c,
                                  at: SIMD3(s * 0.05, m.torso + 0.01, 0.06), euler: SIMD3(0.5, 0, s * 0.45)))
            }
            parts += (0..<4).map { i in node(SCNSphere(radius: 0.009), a, at: SIMD3(0, m.torso * (0.2 + Float(i) * 0.19), 0.15 * m.girth)) }
            return [ItemPiece(socket: .spine, node: group(parts))] + sleeves(m, c, upper: 1.02, lower: 0.95, cuff: c)
        },

        // 下装
        "bottom.jeans": { p, m in
            let c = cloth(p.mainColor, rough: 0.85)
            return [waistband(m, c)] + legs(m, c, thigh: 1.02, shin: 0.98)
        },
        "bottom.shorts": { p, m in
            let c = cloth(p.mainColor)
            return [waistband(m, c)] + legs(m, c, thigh: 0.42, shin: 0)
        },
        "bottom.pleated": { p, m in
            let c = cloth(p.mainColor)
            let a = cloth(p.accentColor)
            var band = waistband(m, a, height: 0.08)
            band = ItemPiece(socket: .hips, node: band.node)
            return [band, skirt(m, c, length: 0.36, flare: 0.13)]
        },
        "bottom.mini": { p, m in
            [skirt(m, cloth(p.mainColor), length: 0.26, flare: 0.08)]
        },
        "bottom.long": { p, m in
            [skirt(m, cloth(p.mainColor), length: (m.thigh + m.shin) * 0.88, flare: 0.22)]
        },
        "bottom.joggers": { p, m in
            let c = cloth(p.mainColor, rough: 0.9)
            let a = cloth(p.accentColor)
            var out = [waistband(m, c)] + legs(m, c, thigh: 1.02, shin: 0.9)
            for s in [Socket.shinL, .shinR] {
                out.append(ItemPiece(socket: s, node: node(SCNTorus(ringRadius: 0.05, pipeRadius: 0.014), a, at: SIMD3(0, -0.9 * m.shin, 0))))
            }
            return out
        },
        "bottom.cargo": { p, m in
            let c = cloth(p.mainColor, rough: 0.9)
            let a = cloth(p.accentColor)
            var out = [waistband(m, c)] + legs(m, c, thigh: 1.02, shin: 0.98, flare: 0.01)
            for (s, side) in [(Socket.thighL, Float(1)), (.thighR, -1)] {
                out.append(ItemPiece(socket: s, node: node(SCNBox(width: 0.05, height: 0.13, length: 0.1, chamferRadius: 0.015), a,
                                                       at: SIMD3(side * 0.085 * m.girth, -0.5 * m.thigh, 0))))
            }
            return out
        },
        "bottom.slacks": { p, m in
            let c = cloth(p.mainColor, rough: 0.6)
            let a = shiny(p.accentColor)
            let buckle = node(SCNBox(width: 0.04, height: 0.03, length: 0.01, chamferRadius: 0.004), a,
                              at: SIMD3(0, 0.06, max(0.15 * m.girth, m.hipWidth / 2 + 0.07 * m.girth) * 0.8))
            return [waistband(m, c), ItemPiece(socket: .hips, node: buckle)] + legs(m, c, thigh: 1.02, shin: 0.99, flare: 0.012)
        },

        // 连衣裙
        "dress.sun": { p, m in
            let c = cloth(p.mainColor)
            return [ItemPiece(socket: .spine, node: shell(m, c, chestOnly: true)), skirt(m, c, length: 0.5, flare: 0.2, top: 0.16)]
        },
        "dress.gown": { p, m in
            let c = cloth(p.mainColor, rough: 0.35)
            let a = shiny(p.accentColor)
            let belt = node(SCNTorus(ringRadius: CGFloat(0.13 * m.girth), pipeRadius: 0.018), a, at: SIMD3(0, m.torso * 0.25, 0),
                            scale: SIMD3(1.15, 1, 0.75))
            return [ItemPiece(socket: .spine, node: group([shell(m, c), belt])),
                    skirt(m, c, length: m.thigh + m.shin + 0.08, flare: 0.42, top: 0.12)]
        },
        "dress.gothic": { p, m in
            let c = cloth(p.mainColor, rough: 0.6)
            let a = cloth(p.accentColor)
            let ruffle = skirt(m, a, length: 0.12, flare: 0.25, top: -0.38)
            return [ItemPiece(socket: .spine, node: shell(m, c))] + sleeves(m, c, upper: 1.02, lower: 0.85, cuff: a) +
                [skirt(m, c, length: 0.5, flare: 0.2, top: 0.12), ruffle]
        },
        "dress.slim": { p, m in
            let c = cloth(p.mainColor, rough: 0.4)
            let g = m.girth
            let w = max(0.15 * g, m.hipWidth / 2 + 0.08 * g)
            let body = node(SCNCylinder(radius: CGFloat(w), height: CGFloat(m.thigh * 1.4)), c, at: SIMD3(0, 0.1 - m.thigh * 0.7, 0),
                            scale: SIMD3(1, 1, 0.8))
            return [ItemPiece(socket: .spine, node: shell(m, c)), ItemPiece(socket: .hips, node: body)]
        },
        "dress.fairy": { p, m in
            let c = cloth(p.mainColor, rough: 0.5)
            let a = glass(p.accentColor, alpha: 0.6)
            var petals: [SCNNode] = []
            for i in 0..<8 {
                let ang = Float(i) / 8 * 2 * .pi
                let petal = node(SCNCone(topRadius: 0.02, bottomRadius: 0.12, height: 0.4), i % 2 == 0 ? c : a,
                                 at: SIMD3(sin(ang) * 0.14, -0.18, cos(ang) * 0.11), scale: SIMD3(1, 1, 0.3))
                petal.simdEulerAngles = SIMD3(cos(ang) * 0.35, ang, -sin(ang) * 0.35)
                petals.append(petal)
            }
            return [ItemPiece(socket: .spine, node: shell(m, c, chestOnly: true)), ItemPiece(socket: .hips, node: group(petals))]
        },

        // 外套
        "outer.jacket": { p, m in
            let c = cloth(p.mainColor, rough: 0.7)
            let a = cloth(p.accentColor)
            let collar = node(SCNTorus(ringRadius: 0.09, pipeRadius: 0.025), a, at: SIMD3(0, m.torso + 0.02, 0), scale: SIMD3(1.2, 1, 1))
            return [ItemPiece(socket: .spine, node: group([shell(m, c, extra: 0.045), collar]))] + sleeves(m, c, upper: 1.04, lower: 0.95)
        },
        "outer.trench": { p, m in
            let c = cloth(p.mainColor, rough: 0.75)
            let a = cloth(p.accentColor)
            let belt = node(SCNTorus(ringRadius: CGFloat(0.14 * m.girth), pipeRadius: 0.02), a, at: SIMD3(0, m.torso * 0.22, 0), scale: SIMD3(1.2, 1, 0.8))
            return [ItemPiece(socket: .spine, node: group([shell(m, c, extra: 0.05), belt])),
                    skirt(m, c, length: m.thigh * 1.15, flare: 0.16, top: 0.08)] + sleeves(m, c, upper: 1.04, lower: 0.97)
        },
        "outer.cardigan": { p, m in
            let c = cloth(p.mainColor, rough: 0.95)
            let a = cloth(p.accentColor)
            let buttons = group((0..<4).map { i in node(SCNSphere(radius: 0.014), a, at: SIMD3(0, m.torso * (0.15 + Float(i) * 0.18), 0.15 * m.girth)) })
            return [ItemPiece(socket: .spine, node: group([shell(m, c, extra: 0.04), buttons]))] + sleeves(m, c, upper: 1.04, lower: 0.9)
        },
        "outer.varsity": { p, m in
            let c = cloth(p.mainColor, rough: 0.7)
            let a = cloth(p.accentColor, rough: 0.6)
            return [ItemPiece(socket: .spine, node: shell(m, c, extra: 0.045))] + sleeves(m, a, upper: 1.04, lower: 0.95, cuff: c)
        },
        "outer.capelet": { p, m in
            let c = cloth(p.mainColor, rough: 0.6)
            let a = shiny(p.accentColor)
            let cape = node(SCNCone(topRadius: 0.12, bottomRadius: CGFloat(m.shoulderWidth * 0.75), height: 0.28), c,
                            at: SIMD3(0, m.torso - 0.06, 0), scale: SIMD3(1, 1, 0.8))
            c.isDoubleSided = true
            let clasp = node(SCNSphere(radius: 0.03), a, at: SIMD3(0, m.torso + 0.04, 0.1))
            return [ItemPiece(socket: .spine, node: group([cape, clasp]))]
        },

        // 鞋
        "shoes.sneakers": { p, m in
            let c = cloth(p.mainColor, rough: 0.6)
            let a = cloth(p.accentColor)
            return [Socket.footL, .footR].map { s in
                ItemPiece(socket: s, node: group([
                    node(SCNBox(width: 0.1, height: 0.07, length: 0.24, chamferRadius: 0.035), c, at: SIMD3(0, -0.01, 0.05)),
                    node(SCNBox(width: 0.105, height: 0.025, length: 0.25, chamferRadius: 0.01), a, at: SIMD3(0, -0.045, 0.05)),
                ]))
            }
        },
        "shoes.boots": { p, m in
            let c = cloth(p.mainColor, rough: 0.5)
            var out: [ItemPiece] = []
            for (f, s) in [(Socket.footL, Socket.shinL), (.footR, .shinR)] {
                out.append(ItemPiece(socket: f, node: node(SCNBox(width: 0.1, height: 0.08, length: 0.23, chamferRadius: 0.03), c, at: SIMD3(0, -0.015, 0.05))))
                out.append(ItemPiece(socket: s, node: tube(m.shin, 0.5, 1.0, r0: 0.064 * m.girth, r1: 0.058 * m.girth, c)))
            }
            return out
        },
        "shoes.heels": { p, m in
            let c = cloth(p.mainColor, rough: 0.25)
            return [Socket.footL, .footR].map { s in
                ItemPiece(socket: s, node: group([
                    node(SCNBox(width: 0.075, height: 0.045, length: 0.2, chamferRadius: 0.02), c, at: SIMD3(0, -0.01, 0.06), euler: SIMD3(0.18, 0, 0)),
                    node(SCNCylinder(radius: 0.01, height: 0.07), c, at: SIMD3(0, -0.04, -0.03)),
                ]))
            }
        },
        "shoes.sandals": { p, m in
            let c = cloth(p.mainColor)
            let a = cloth(p.accentColor)
            return [Socket.footL, .footR].map { s in
                ItemPiece(socket: s, node: group([
                    node(SCNBox(width: 0.095, height: 0.02, length: 0.23, chamferRadius: 0.008), c, at: SIMD3(0, -0.05, 0.05)),
                    node(SCNTorus(ringRadius: 0.045, pipeRadius: 0.008), a, at: SIMD3(0, -0.02, 0.06), euler: SIMD3(.pi / 2, 0, 0)),
                ]))
            }
        },
        "shoes.maryjane": { p, m in
            let c = cloth(p.mainColor, rough: 0.3)
            let a = cloth(p.accentColor)
            return [Socket.footL, .footR].map { s in
                ItemPiece(socket: s, node: group([
                    node(SCNCapsule(capRadius: 0.05, height: 0.22), c, at: SIMD3(0, -0.02, 0.05), scale: SIMD3(1, 0.65, 1), euler: SIMD3(.pi / 2, 0, 0)),
                    node(SCNBox(width: 0.11, height: 0.012, length: 0.025, chamferRadius: 0.005), a, at: SIMD3(0, 0.015, 0.03)),
                ]))
            }
        },

        // 帽饰
        "hat.beanie": { p, m in
            let (c, r) = skull(m)
            let mat = cloth(p.mainColor, rough: 0.95)
            let pom = node(SCNSphere(radius: CGFloat(r * 0.25)), cloth(p.accentColor, rough: 1), at: c + SIMD3(0, r * 1.25, -r * 0.1))
            return [ItemPiece(socket: .head, node: group([node(SCNSphere(radius: CGFloat(r * 1.08)), mat, at: c + SIMD3(0, r * 0.3, -r * 0.1),
                                                           scale: SIMD3(1, 0.95, 1)), pom]))]
        },
        "hat.cap": { p, m in
            let (c, r) = skull(m)
            let mat = cloth(p.mainColor)
            let brim = node(SCNCylinder(radius: CGFloat(r * 0.7), height: 0.012), cloth(p.accentColor), at: c + SIMD3(0, r * 0.55, r * 0.85),
                            scale: SIMD3(1, 1, 0.7), euler: SIMD3(0.12, 0, 0))
            return [ItemPiece(socket: .head, node: group([node(SCNSphere(radius: CGFloat(r * 1.06)), mat, at: c + SIMD3(0, r * 0.4, -r * 0.08),
                                                           scale: SIMD3(1, 0.8, 1)), brim]))]
        },
        "hat.witch": { p, m in
            let (c, r) = skull(m)
            let mat = cloth(p.mainColor, rough: 0.7)
            let a = cloth(p.accentColor)
            return [ItemPiece(socket: .head, node: group([
                node(SCNCylinder(radius: CGFloat(r * 2.1), height: 0.015), mat, at: c + SIMD3(0, r * 0.7, 0)),
                node(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 1.0), height: CGFloat(r * 3.0)), mat, at: c + SIMD3(0, r * 2.15, -r * 0.15),
                     euler: SIMD3(-0.25, 0, 0)),
                node(SCNTorus(ringRadius: CGFloat(r * 0.98), pipeRadius: CGFloat(r * 0.07)), a, at: c + SIMD3(0, r * 0.85, 0)),
            ]))]
        },
        "hat.beret": { p, m in
            let (c, r) = skull(m)
            return [ItemPiece(socket: .head, node: node(SCNSphere(radius: CGFloat(r * 1.1)), cloth(p.mainColor, rough: 0.95),
                                                    at: c + SIMD3(r * 0.15, r * 0.75, -r * 0.05), scale: SIMD3(1.05, 0.38, 1.05),
                                                    euler: SIMD3(0, 0, -0.25)))]
        },
        "hat.catears": { p, m in
            let (c, r) = skull(m)
            let mat = cloth(p.mainColor, rough: 0.8)
            let inner = cloth(p.accentColor)
            var parts: [SCNNode] = []
            for s: Float in [1, -1] {
                parts.append(node(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 0.38), height: CGFloat(r * 0.7)), mat,
                                  at: c + SIMD3(s * r * 0.55, r * 1.05, -r * 0.05), scale: SIMD3(1, 1, 0.45), euler: SIMD3(0, 0, -s * 0.35)))
                parts.append(node(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 0.24), height: CGFloat(r * 0.5)), inner,
                                  at: c + SIMD3(s * r * 0.55, r * 1.0, r * 0.03), scale: SIMD3(1, 1, 0.3), euler: SIMD3(0, 0, -s * 0.35)))
            }
            parts.append(node(SCNTorus(ringRadius: CGFloat(r * 0.98), pipeRadius: CGFloat(r * 0.04)), mat, at: c + SIMD3(0, r * 0.45, 0),
                              euler: SIMD3(0, 0, .pi / 2), scale: SIMD3(1, 1, 0.95)))
            return [ItemPiece(socket: .head, node: group(parts))]
        },
        "hat.crown": { p, m in
            let (c, r) = skull(m)
            let gold = shiny(p.mainColor)
            let gem = cloth(p.accentColor, rough: 0.1)
            var parts = [node(SCNTorus(ringRadius: CGFloat(r * 0.55), pipeRadius: CGFloat(r * 0.06)), gold, at: c + SIMD3(0, r * 1.0, 0))]
            for i in 0..<6 {
                let a = Float(i) / 6 * 2 * .pi
                parts.append(node(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 0.1), height: CGFloat(r * 0.35)), gold,
                                  at: c + SIMD3(sin(a) * r * 0.55, r * 1.17, cos(a) * r * 0.55)))
                if i == 0 { parts.append(node(SCNSphere(radius: CGFloat(r * 0.08)), gem, at: c + SIMD3(0, r * 1.02, r * 0.6))) }
            }
            return [ItemPiece(socket: .head, node: group(parts))]
        },
        "hat.sunhat": { p, m in
            let (c, r) = skull(m)
            let straw = cloth(p.mainColor, rough: 0.9)
            let band = cloth(p.accentColor)
            return [ItemPiece(socket: .head, node: group([
                node(SCNCylinder(radius: CGFloat(r * 2.2), height: 0.012), straw, at: c + SIMD3(0, r * 0.7, 0)),
                node(SCNCylinder(radius: CGFloat(r * 1.0), height: CGFloat(r * 0.6)), straw, at: c + SIMD3(0, r * 1.0, 0)),
                node(SCNTorus(ringRadius: CGFloat(r * 1.0), pipeRadius: CGFloat(r * 0.06)), band, at: c + SIMD3(0, r * 0.8, 0)),
            ]))]
        },
        "hat.ribbon": { p, m in
            let (c, r) = skull(m)
            let mat = cloth(p.mainColor, rough: 0.4)
            return [ItemPiece(socket: .head, node: group([
                node(SCNSphere(radius: CGFloat(r * 0.12)), mat, at: c + SIMD3(r * 0.55, r * 0.9, -r * 0.2)),
                node(SCNCone(topRadius: CGFloat(r * 0.05), bottomRadius: CGFloat(r * 0.3), height: CGFloat(r * 0.4)), mat,
                     at: c + SIMD3(r * 0.35, r * 0.95, -r * 0.2), scale: SIMD3(1, 1, 0.3), euler: SIMD3(0, 0, 1.3)),
                node(SCNCone(topRadius: CGFloat(r * 0.05), bottomRadius: CGFloat(r * 0.3), height: CGFloat(r * 0.4)), mat,
                     at: c + SIMD3(r * 0.75, r * 0.85, -r * 0.2), scale: SIMD3(1, 1, 0.3), euler: SIMD3(0, 0, -1.6)),
            ]))]
        },

        // 眼镜
        "face.round": { p, m in
            let (c, r) = skull(m)
            let frame = shiny(p.mainColor)
            var parts: [SCNNode] = []
            for s: Float in [1, -1] {
                parts.append(node(SCNTorus(ringRadius: CGFloat(r * 0.2), pipeRadius: CGFloat(r * 0.022)), frame,
                                  at: c + SIMD3(s * r * 0.34, r * 0.02, r * 0.9), euler: SIMD3(.pi / 2, 0, 0)))
                parts.append(node(SCNCylinder(radius: CGFloat(r * 0.19), height: 0.002), glass(.white, alpha: 0.25),
                                  at: c + SIMD3(s * r * 0.34, r * 0.02, r * 0.9), euler: SIMD3(.pi / 2, 0, 0)))
            }
            parts.append(node(SCNCylinder(radius: CGFloat(r * 0.018), height: CGFloat(r * 0.28)), frame, at: c + SIMD3(0, r * 0.05, r * 0.92),
                              euler: SIMD3(0, 0, .pi / 2)))
            return [ItemPiece(socket: .head, node: group(parts))]
        },
        "face.sunglasses": { p, m in
            let (c, r) = skull(m)
            let lens = cloth(p.mainColor, rough: 0.05, metal: 0.4)
            let frame = shiny(p.accentColor)
            return [ItemPiece(socket: .head, node: group([
                node(SCNBox(width: CGFloat(r * 0.42), height: CGFloat(r * 0.24), length: 0.006, chamferRadius: 0.01), lens, at: c + SIMD3(r * 0.34, 0, r * 0.9)),
                node(SCNBox(width: CGFloat(r * 0.42), height: CGFloat(r * 0.24), length: 0.006, chamferRadius: 0.01), lens, at: c + SIMD3(-r * 0.34, 0, r * 0.9)),
                node(SCNBox(width: CGFloat(r * 1.15), height: 0.008, length: 0.008, chamferRadius: 0), frame, at: c + SIMD3(0, r * 0.12, r * 0.91)),
            ]))]
        },
        "face.heart": { p, m in
            let (c, r) = skull(m)
            let lens = cloth(p.mainColor, rough: 0.2)
            var parts: [SCNNode] = []
            for s: Float in [1, -1] {
                let heart = UIBezierPath()
                heart.move(to: CGPoint(x: 0, y: -0.5))
                heart.addCurve(to: CGPoint(x: 0, y: 0.25), controlPoint1: CGPoint(x: 0.6, y: -0.1), controlPoint2: CGPoint(x: 0.5, y: 0.6))
                heart.addCurve(to: CGPoint(x: 0, y: -0.5), controlPoint1: CGPoint(x: -0.5, y: 0.6), controlPoint2: CGPoint(x: -0.6, y: -0.1))
                let shape = SCNShape(path: heart, extrusionDepth: 0.08)
                parts.append(node(shape, lens, at: c + SIMD3(s * r * 0.34, r * 0.02, r * 0.9), scale: SIMD3(repeating: r * 0.42)))
            }
            return [ItemPiece(socket: .head, node: group(parts))]
        },
        "face.monocle": { p, m in
            let (c, r) = skull(m)
            let gold = shiny(p.mainColor)
            return [ItemPiece(socket: .head, node: group([
                node(SCNTorus(ringRadius: CGFloat(r * 0.2), pipeRadius: CGFloat(r * 0.025)), gold, at: c + SIMD3(r * 0.34, r * 0.02, r * 0.9),
                     euler: SIMD3(.pi / 2, 0, 0)),
                node(SCNCylinder(radius: 0.002, height: CGFloat(r * 1.2)), gold, at: c + SIMD3(r * 0.5, -r * 0.55, r * 0.8)),
            ]))]
        },

        // 配饰
        "acc.pearls": { p, m in
            let pearl = cloth(p.mainColor, rough: 0.15)
            let beads = (0..<18).map { i -> SCNNode in
                let a = Float(i) / 18 * 2 * .pi
                return node(SCNSphere(radius: 0.012), pearl, at: SIMD3(sin(a) * 0.085, m.torso + 0.0 - (cos(a) > 0 ? cos(a) * 0.05 : 0), cos(a) * 0.075))
            }
            return [ItemPiece(socket: .spine, node: group(beads))]
        },
        "acc.scarf": { p, m in
            let c = cloth(p.mainColor, rough: 1)
            let a = cloth(p.accentColor, rough: 1)
            return [ItemPiece(socket: .spine, node: group([
                node(SCNTorus(ringRadius: 0.085, pipeRadius: 0.045), c, at: SIMD3(0, m.torso + 0.03, 0), scale: SIMD3(1.1, 1, 1)),
                node(SCNBox(width: 0.09, height: 0.32, length: 0.03, chamferRadius: 0.012), c, at: SIMD3(0.06, m.torso - 0.14, 0.13), euler: SIMD3(0.15, 0, 0.1)),
                node(SCNBox(width: 0.09, height: 0.03, length: 0.035, chamferRadius: 0.01), a, at: SIMD3(0.075, m.torso - 0.29, 0.155)),
            ]))]
        },
        "acc.choker": { p, m in
            [ItemPiece(socket: .head, node: node(SCNTorus(ringRadius: 0.058, pipeRadius: 0.009), cloth(p.mainColor, rough: 0.4), at: SIMD3(0, -0.08, 0)))]
        },
        "acc.bag": { p, m in
            let c = cloth(p.mainColor, rough: 0.5)
            let a = shiny(p.accentColor)
            return [ItemPiece(socket: .hips, node: group([
                node(SCNBox(width: 0.18, height: 0.13, length: 0.06, chamferRadius: 0.02), c, at: SIMD3(0.2 * m.girth + 0.05, -0.05, 0.02)),
                node(SCNSphere(radius: 0.012), a, at: SIMD3(0.2 * m.girth + 0.05, -0.02, 0.055)),
            ])), ItemPiece(socket: .spine, node: node(SCNTorus(ringRadius: CGFloat(0.22 * m.girth), pipeRadius: 0.008), c,
                                                   at: SIMD3(0, m.torso * 0.45, 0), scale: SIMD3(0.9, 1, 0.75), euler: SIMD3(0, 0, 0.75)))]
        },
        "acc.earrings": { p, m in
            let (c, r) = skull(m)
            let gem = cloth(p.mainColor, rough: 0.1, metal: 0.3)
            return [ItemPiece(socket: .head, node: group([1, -1].map { (s: Float) in
                node(SCNSphere(radius: CGFloat(r * 0.07)), gem, at: c + SIMD3(s * r * 0.98, -r * 0.3, 0))
            }))]
        },

        // 背饰
        "back.angel": { p, m in
            let white = cloth(p.mainColor, rough: 0.6)
            let pts: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: 0.35, y: 0.45), CGPoint(x: 0.75, y: 0.35),
                                  CGPoint(x: 0.6, y: 0.0), CGPoint(x: 0.55, y: -0.35), CGPoint(x: 0.2, y: -0.25), CGPoint(x: 0, y: -0.05)]
            return [ItemPiece(socket: .spine, node: group([1, -1].map { (s: Float) in
                node(wing(pts, depth: 0.03, white), white, at: SIMD3(s * 0.05, m.torso * 0.75, -0.14), scale: SIMD3(s, 1, 1), euler: SIMD3(0, -s * 0.5, 0))
            }))]
        },
        "back.bat": { p, m in
            let dark = cloth(p.mainColor, rough: 0.4)
            let pts: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.35), CGPoint(x: 0.7, y: 0.3),
                                  CGPoint(x: 0.55, y: 0.05), CGPoint(x: 0.6, y: -0.25), CGPoint(x: 0.35, y: -0.05), CGPoint(x: 0.25, y: -0.3),
                                  CGPoint(x: 0.12, y: -0.08), CGPoint(x: 0, y: -0.1)]
            return [ItemPiece(socket: .spine, node: group([1, -1].map { (s: Float) in
                node(wing(pts, depth: 0.02, dark), dark, at: SIMD3(s * 0.05, m.torso * 0.72, -0.14), scale: SIMD3(s, 1, 1), euler: SIMD3(0, -s * 0.6, 0))
            }))]
        },
        "back.butterfly": { p, m in
            let a = glass(p.mainColor, alpha: 0.7)
            let b = glass(p.accentColor, alpha: 0.7)
            var parts: [SCNNode] = []
            for s: Float in [1, -1] {
                parts.append(node(SCNSphere(radius: 0.2), a, at: SIMD3(s * 0.2, m.torso * 0.8, -0.16), scale: SIMD3(1, 1.1, 0.05), euler: SIMD3(0, -s * 0.4, s * 0.3)))
                parts.append(node(SCNSphere(radius: 0.13), b, at: SIMD3(s * 0.15, m.torso * 0.4, -0.15), scale: SIMD3(1, 1.2, 0.05), euler: SIMD3(0, -s * 0.4, -s * 0.3)))
            }
            return [ItemPiece(socket: .spine, node: group(parts))]
        },
        "back.cape": { p, m in
            let c = cloth(p.mainColor, rough: 0.6)
            c.isDoubleSided = true
            let a = cloth(p.accentColor)
            a.isDoubleSided = true
            let len = m.torso + m.thigh + 0.1
            return [ItemPiece(socket: .spine, node: group([
                node(SCNPlane(width: CGFloat(m.shoulderWidth * 1.1), height: CGFloat(len)), c, at: SIMD3(0, m.torso - len / 2, -0.15), euler: SIMD3(-0.08, 0, 0)),
                node(SCNPlane(width: CGFloat(m.shoulderWidth * 1.08), height: CGFloat(len - 0.01)), a, at: SIMD3(0, m.torso - len / 2, -0.148), euler: SIMD3(-0.08, .pi, 0)),
            ]))]
        },
        "back.backpack": { p, m in
            let c = cloth(p.mainColor, rough: 0.7)
            let a = cloth(p.accentColor)
            return [ItemPiece(socket: .spine, node: group([
                node(SCNBox(width: 0.28, height: 0.34, length: 0.14, chamferRadius: 0.06), c, at: SIMD3(0, m.torso * 0.5, -0.2)),
                node(SCNBox(width: 0.2, height: 0.12, length: 0.04, chamferRadius: 0.03), a, at: SIMD3(0, m.torso * 0.38, -0.28)),
            ]))]
        },

        // 手持
        "hand.umbrella": { p, m in
            let canopy = cloth(p.mainColor, rough: 0.5)
            canopy.isDoubleSided = true
            let shaft = shiny(p.accentColor)
            return [ItemPiece(socket: .handR, node: group([
                node(SCNCylinder(radius: 0.008, height: 0.85), shaft, at: SIMD3(0, 0.3, 0.02)),
                node(SCNCone(topRadius: 0, bottomRadius: 0.5, height: 0.22), canopy, at: SIMD3(0, 0.78, 0.02)),
            ]))]
        },
        "hand.wand": { p, m in
            let stick = shiny(p.accentColor)
            let starMat = cloth(p.mainColor, rough: 0.2)
            starMat.emission.contents = p.mainColor.withAlphaComponent(0.5)
            return [ItemPiece(socket: .handR, node: group([
                node(SCNCylinder(radius: 0.008, height: 0.32), stick, at: SIMD3(0, 0.12, 0.03)),
                node(star(radius: 0.06, depth: 0.02, starMat), starMat, at: SIMD3(0, 0.3, 0.03)),
            ]))]
        },
        "hand.bouquet": { p, m in
            let wrap = cloth(p.accentColor)
            let flowers = (0..<7).map { i -> SCNNode in
                let a = Float(i) / 7 * 2 * .pi
                return node(SCNSphere(radius: 0.035), cloth(p.mainColor, rough: 0.7), at: SIMD3(sin(a) * 0.05, 0.2 + Float(i % 2) * 0.02, cos(a) * 0.05 + 0.03))
            }
            return [ItemPiece(socket: .handR, node: group([node(SCNCone(topRadius: 0.09, bottomRadius: 0.02, height: 0.2), wrap, at: SIMD3(0, 0.07, 0.03))] + flowers))]
        },
        "hand.tea": { p, m in
            let cup = glass(p.mainColor, alpha: 0.75)
            let straw = cloth(p.accentColor)
            return [ItemPiece(socket: .handR, node: group([
                node(SCNCone(topRadius: 0.042, bottomRadius: 0.034, height: 0.13), cup, at: SIMD3(0, 0.02, 0.04)),
                node(SCNCylinder(radius: 0.006, height: 0.12), straw, at: SIMD3(0.01, 0.12, 0.04), euler: SIMD3(0, 0, -0.15)),
            ]))]
        },
    ]
}
