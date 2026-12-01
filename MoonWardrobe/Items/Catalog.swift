import Foundation
import SceneKit
import simd

/// 衣柜目录：内置单品 + 玩家导入的单品。
struct Catalog {
    var items: [ItemDef]

    func item(_ id: String) -> ItemDef? { items.first { $0.id == id } }
    func items(in slot: Slot) -> [ItemDef] { items.filter { $0.slot == slot } }

    static let builtIn = Catalog(items: BuiltInItems.all)

    /// 内置 + 导入。
    static func merged(with imported: [ItemDef]) -> Catalog {
        Catalog(items: BuiltInItems.all + imported)
    }
}

/// 全部内置单品（原创造型，由 ItemFactory 程序化生成）。
enum BuiltInItems {
    private static func p(_ main: UInt32, _ accent: UInt32) -> ItemPalette { ItemPalette(main: main, accent: accent) }
    private static func item(_ id: String, _ name: String, _ slot: Slot, _ tags: [StyleTag], _ price: Int, _ variants: [ItemPalette]) -> ItemDef {
        ItemDef(id: id, name: name, slot: slot, tags: tags, price: price, variants: variants, builder: id, imported: nil)
    }

    static let hairColors = [p(0x2B1D16, 0xE86A92), p(0x8A5A3C, 0xF2C14E), p(0xE8C77A, 0x6FA8DC), p(0xF29BC0, 0xFFFFFF),
                             p(0x7EC8E3, 0xFFFFFF), p(0xD9D9DE, 0x9B7EDE), p(0xB23A48, 0x222222)]

    static let all: [ItemDef] = [
        // 发型
        item("hair.short", "清爽短发", .hair, [.casual, .sporty, .cool], 0, hairColors),
        item("hair.bob", "波波头", .hair, [.cute, .casual, .elegant], 0, hairColors),
        item("hair.long", "长直发", .hair, [.elegant, .casual, .gothic], 0, hairColors),
        item("hair.ponytail", "高马尾", .hair, [.sporty, .cute, .summer], 60, hairColors),
        item("hair.twintails", "双马尾", .hair, [.cute, .fantasy, .street], 90, hairColors),
        item("hair.bun", "丸子头", .hair, [.cute, .elegant, .summer], 60, hairColors),
        item("hair.spiky", "刺猬头", .hair, [.cool, .street, .fantasy], 80, hairColors),
        item("hair.curly", "蓬松卷发", .hair, [.cute, .casual, .winter], 80, hairColors),

        // 上衣
        item("top.tee", "基础 T 恤", .top, [.casual, .summer, .sporty], 0,
             [p(0xFFFFFF, 0x333333), p(0x1F1F24, 0xFFFFFF), p(0xF6A5C0, 0xFFFFFF), p(0x8EC9F0, 0xFFFFFF), p(0xFFD966, 0x333333)]),
        item("top.longsleeve", "长袖衫", .top, [.casual, .winter], 0,
             [p(0xEDE6DA, 0x9C7B5B), p(0x384B6E, 0xFFFFFF), p(0x7A9E7E, 0xF5F0E6)]),
        item("top.tank", "背心", .top, [.sporty, .summer, .street], 30, [p(0xFFFFFF, 0x000000), p(0x111111, 0xFFFFFF), p(0xFF7F50, 0xFFFFFF)]),
        item("top.crop", "短款上衣", .top, [.street, .summer, .cool], 70, [p(0x111111, 0xE84A5F), p(0xF6A5C0, 0xFFFFFF), p(0xC3F0CA, 0x333333)]),
        item("top.hoodie", "连帽卫衣", .top, [.street, .casual, .winter, .sporty], 90,
             [p(0x9AA0A6, 0x333333), p(0x2D2D34, 0xFF5A5F), p(0xFFB7C5, 0xFFFFFF), p(0xB5E48C, 0x34A0A4)]),
        item("top.sailor", "水手领衫", .top, [.cute, .elegant, .summer], 110, [p(0xFFFFFF, 0x1D3557), p(0xFFFFFF, 0xC1121F), p(0xE7F0FF, 0x5E60CE)]),
        item("top.sweater", "粗针毛衣", .top, [.winter, .casual, .cute], 100, [p(0xF2E8CF, 0xBC4749), p(0xA26769, 0xECE2D0), p(0x6D597A, 0xE5D9F2)]),

        item("top.blouse", "衬衫", .top, [.elegant, .cool, .casual], 80, [p(0xF8F9FA, 0x2B2D42), p(0x111111, 0xD4AF37), p(0xC2A878, 0xF8F9FA), p(0xBDE0FE, 0x1D3557)]),

        // 下装
        item("bottom.jeans", "牛仔裤", .bottom, [.casual, .street, .cool], 0, [p(0x3D5A80, 0xE0FBFC), p(0x1B263B, 0xC0C0C0), p(0x98C1D9, 0xFFFFFF)]),
        item("bottom.shorts", "短裤", .bottom, [.summer, .sporty, .casual], 0, [p(0x98C1D9, 0xFFFFFF), p(0xF4E1C1, 0x6B4F3A), p(0x222222, 0xFFFFFF)]),
        item("bottom.pleated", "百褶裙", .bottom, [.cute, .elegant], 80, [p(0x1D3557, 0xFFFFFF), p(0xB23A48, 0x222222), p(0x5E548E, 0xF2E9E4), p(0xF6A5C0, 0xFFFFFF)]),
        item("bottom.mini", "迷你裙", .bottom, [.cute, .street, .summer], 60, [p(0x111111, 0x111111), p(0xFF8FAB, 0xFFFFFF), p(0xE9C46A, 0x264653)]),
        item("bottom.long", "长裙", .bottom, [.elegant, .gothic, .fantasy], 100, [p(0xF1FAEE, 0xA8DADC), p(0x2B2D42, 0x8D99AE), p(0x9D8189, 0xF4ACB7)]),
        item("bottom.joggers", "运动裤", .bottom, [.sporty, .street, .casual], 70, [p(0x2F3E46, 0xFFFFFF), p(0x9AA0A6, 0xE63946), p(0xC9ADA7, 0x22223B)]),
        item("bottom.cargo", "工装裤", .bottom, [.street, .cool], 90, [p(0x606C38, 0x283618), p(0xDDA15E, 0x6B4F3A), p(0x222222, 0x444444)]),
        item("bottom.slacks", "西装裤", .bottom, [.elegant, .cool], 90, [p(0x2B2D42, 0x8D99AE), p(0x111111, 0x444444), p(0xC2A878, 0x6B4F3A), p(0xF8F9FA, 0xADB5BD)]),

        // 连衣裙
        item("dress.sun", "夏日连衣裙", .dress, [.summer, .cute, .casual], 90, [p(0xFFE5A5, 0xFF9F1C), p(0xBDE0FE, 0xFFFFFF), p(0xFFC8DD, 0xFFFFFF)]),
        item("dress.gown", "星光礼服", .dress, [.elegant, .fantasy], 260, [p(0x22223B, 0xF2C14E), p(0xC9184A, 0xFFD700), p(0xE0C3FC, 0xFFFFFF), p(0xF8F9FA, 0xADB5BD)]),
        item("dress.gothic", "暗夜蕾丝裙", .dress, [.gothic, .elegant, .fantasy], 200, [p(0x1A1A1D, 0x6F2232), p(0x2D0B3A, 0xB497D6), p(0x111111, 0xFFFFFF)]),
        item("dress.slim", "修身长裙", .dress, [.elegant, .cool], 180, [p(0x111111, 0xD4AF37), p(0x8B0000, 0xFFD700), p(0x2A9D8F, 0xE9C46A)]),
        item("dress.fairy", "花瓣仙子裙", .dress, [.fantasy, .cute], 240, [p(0xB8F2E6, 0xFFA69E), p(0xFFC6FF, 0xBDB2FF), p(0xCAFFBF, 0xFDFFB6)]),

        // 外套
        item("outer.jacket", "机车夹克", .outer, [.cool, .street, .winter], 150, [p(0x1A1A1A, 0x777777), p(0x6B3E26, 0x2B1D16), p(0x9B2226, 0x222222)]),
        item("outer.trench", "风衣", .outer, [.elegant, .cool, .winter], 220, [p(0xC2A878, 0x6B4F3A), p(0x2B2D42, 0x8D99AE), p(0x5F0F40, 0xFB8B24)]),
        item("outer.cardigan", "针织开衫", .outer, [.cute, .casual, .winter], 110, [p(0xF6E7CB, 0xA26769), p(0xFFC8DD, 0xFFFFFF), p(0x84A59D, 0xF6F4D2)]),
        item("outer.varsity", "棒球外套", .outer, [.sporty, .street, .casual], 140, [p(0x1D3557, 0xF1FAEE), p(0x9B2226, 0xE9D8A6), p(0x2D6A4F, 0xF1FAEE)]),
        item("outer.capelet", "魔法短斗篷", .outer, [.fantasy, .elegant, .gothic], 160, [p(0x3A0CA3, 0xFFD60A), p(0x7B2CBF, 0xE0AAFF), p(0x9D0208, 0xFFBA08)]),

        // 鞋
        item("shoes.sneakers", "运动鞋", .shoes, [.sporty, .casual, .street], 0, [p(0xFFFFFF, 0xDDDDDD), p(0x111111, 0xFFFFFF), p(0xFF5D8F, 0xFFFFFF), p(0x4CC9F0, 0xFFFFFF)]),
        item("shoes.boots", "长靴", .shoes, [.cool, .winter, .gothic], 120, [p(0x2B1D16, 0x000000), p(0x111111, 0x333333), p(0xC2A878, 0x6B4F3A)]),
        item("shoes.heels", "高跟鞋", .shoes, [.elegant], 130, [p(0x111111, 0x111111), p(0xC9184A, 0xC9184A), p(0xF2C14E, 0xF2C14E), p(0xF8F9FA, 0xF8F9FA)]),
        item("shoes.sandals", "凉鞋", .shoes, [.summer, .casual], 50, [p(0xC2A878, 0x6B4F3A), p(0xFFFFFF, 0x4CC9F0), p(0x111111, 0xF2C14E)]),
        item("shoes.maryjane", "玛丽珍鞋", .shoes, [.cute, .elegant, .gothic], 90, [p(0x111111, 0x111111), p(0x8B0000, 0x8B0000), p(0xF6A5C0, 0xFFFFFF)]),

        // 帽饰
        item("hat.beanie", "毛线帽", .hat, [.winter, .casual, .street], 50, [p(0xE63946, 0xFFFFFF), p(0x264653, 0xE9C46A), p(0xF1FAEE, 0xA8DADC)]),
        item("hat.cap", "棒球帽", .hat, [.sporty, .street, .summer], 50, [p(0x1D3557, 0xFFFFFF), p(0x111111, 0xE63946), p(0xFFFFFF, 0x4CC9F0)]),
        item("hat.witch", "巫师帽", .hat, [.fantasy, .gothic], 150, [p(0x22223B, 0x9D4EDD), p(0x111111, 0xF77F00), p(0x2D6A4F, 0xFFD60A)]),
        item("hat.beret", "贝雷帽", .hat, [.elegant, .cute, .winter], 70, [p(0xB23A48, 0xB23A48), p(0x111111, 0x111111), p(0xF2E8CF, 0xF2E8CF)]),
        item("hat.catears", "猫耳发箍", .hat, [.cute, .fantasy, .street], 80, [p(0x111111, 0xF6A5C0), p(0xFFFFFF, 0xF6A5C0), p(0xF4A261, 0xFFE8D6)]),
        item("hat.crown", "小皇冠", .hat, [.elegant, .fantasy], 300, [p(0xF2C14E, 0xC9184A), p(0xD9D9DE, 0x4CC9F0), p(0xF4ACB7, 0x9D4EDD)]),
        item("hat.sunhat", "草编遮阳帽", .hat, [.summer, .elegant, .casual], 80, [p(0xE9D8A6, 0x9B2226), p(0xF8F9FA, 0x111111), p(0xE9D8A6, 0x4CC9F0)]),
        item("hat.ribbon", "蝴蝶结", .hat, [.cute, .elegant], 40, [p(0xFF5D8F, 0xFF5D8F), p(0x111111, 0x111111), p(0xFFFFFF, 0xFFFFFF), p(0x4CC9F0, 0x4CC9F0)]),

        // 眼镜
        item("face.round", "圆框眼镜", .face, [.casual, .cute, .elegant], 40, [p(0x6B4F3A, 0), p(0xF2C14E, 0), p(0x111111, 0)]),
        item("face.sunglasses", "墨镜", .face, [.cool, .summer, .street], 60, [p(0x111111, 0x444444), p(0x5E3023, 0xF2C14E), p(0x4CC9F0, 0xD9D9DE)]),
        item("face.heart", "爱心眼镜", .face, [.cute, .summer, .fantasy], 70, [p(0xFF5D8F, 0), p(0xFFD60A, 0), p(0x9D4EDD, 0)]),
        item("face.monocle", "单片眼镜", .face, [.elegant, .gothic], 90, [p(0xF2C14E, 0), p(0xD9D9DE, 0)]),

        // 配饰
        item("acc.pearls", "珍珠项链", .accessory, [.elegant], 120, [p(0xFFF8F0, 0), p(0x111111, 0), p(0xF6A5C0, 0)]),
        item("acc.scarf", "围巾", .accessory, [.winter, .casual, .cute], 60, [p(0xE63946, 0xF1FAEE), p(0xE9C46A, 0x264653), p(0xF1FAEE, 0x6D597A)]),
        item("acc.choker", "颈链", .accessory, [.gothic, .cool, .street], 40, [p(0x111111, 0), p(0x8B0000, 0), p(0xD9D9DE, 0)]),
        item("acc.bag", "斜挎包", .accessory, [.casual, .street, .elegant], 90, [p(0x6B3E26, 0xF2C14E), p(0x111111, 0xD9D9DE), p(0xF6A5C0, 0xF2C14E)]),
        item("acc.earrings", "宝石耳坠", .accessory, [.elegant, .fantasy], 80, [p(0x4CC9F0, 0), p(0xC9184A, 0), p(0x2D6A4F, 0)]),

        // 背饰
        item("back.angel", "天使之翼", .back, [.fantasy, .elegant, .cute], 280, [p(0xFFFFFF, 0), p(0xFFE5EC, 0), p(0xFFF3B0, 0)]),
        item("back.bat", "蝙蝠之翼", .back, [.gothic, .fantasy, .cool], 260, [p(0x1A1A1D, 0), p(0x4A0E4E, 0), p(0x6F2232, 0)]),
        item("back.butterfly", "蝶翼", .back, [.fantasy, .cute, .summer], 240, [p(0x4CC9F0, 0xF72585), p(0xFFD60A, 0xFF8500), p(0xC77DFF, 0x80FFDB)]),
        item("back.cape", "长披风", .back, [.fantasy, .cool, .gothic], 180, [p(0x9B2226, 0xF2C14E), p(0x111111, 0x6F2232), p(0x1D3557, 0xF1FAEE)]),
        item("back.backpack", "双肩包", .back, [.casual, .sporty, .cute], 70, [p(0xF4A261, 0x264653), p(0xF6A5C0, 0xFFFFFF), p(0x2D3142, 0xEF8354)]),

        // 手持
        item("hand.umbrella", "小伞", .hand, [.cute, .elegant, .summer], 90, [p(0xF6A5C0, 0xF2C14E), p(0x111111, 0xD9D9DE), p(0x4CC9F0, 0xFFFFFF)]),
        item("hand.wand", "星星魔杖", .hand, [.fantasy, .cute], 130, [p(0xFFD60A, 0xF8F9FA), p(0xF72585, 0xF2C14E), p(0x80FFDB, 0xC77DFF)]),
        item("hand.bouquet", "花束", .hand, [.elegant, .cute], 80, [p(0xFF5D8F, 0xF8F9FA), p(0xFFD60A, 0x2D6A4F), p(0xC77DFF, 0xF8F9FA)]),
        item("hand.tea", "珍珠奶茶", .hand, [.casual, .cute, .street, .summer], 40, [p(0xE9D8A6, 0xF72585), p(0xF6A5C0, 0x111111), p(0xB5E48C, 0x4CC9F0)]),
    ]

    /// 新玩家初始拥有：价格为 0 的单品。
    static var starterIDs: Set<String> { Set(all.filter { $0.price == 0 }.map(\.id)) }
}

/// 导入单品的模型缓存与摆放。
@MainActor
enum ImportedItems {
    private static var cache: [String: SCNNode] = [:]

    nonisolated static var directory: URL {
        let d = URL.documentsDirectory.appending(path: "Wardrobe", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    nonisolated static func url(_ modelPath: String) -> URL { URL.documentsDirectory.appending(path: modelPath) }

    /// 读入模型（只需一次），把它居中并缩放到最长边 0.3 m。
    static func preload(_ placement: ImportedPlacement) async throws {
        if cache[placement.modelPath] != nil { return }
        let scene = try await ModelLoader.load(url(placement.modelPath))
        cache[placement.modelPath] = normalized(scene)
    }

    static func preload(_ items: [ItemDef]) async {
        for item in items {
            if let p = item.imported { try? await preload(p) }
        }
    }

    static func isLoaded(_ placement: ImportedPlacement) -> Bool { cache[placement.modelPath] != nil }

    static func normalized(_ scene: SCNScene) -> SCNNode {
        let content = SCNNode()
        for c in scene.rootNode.childNodes {
            c.removeFromParentNode()
            content.addChildNode(c)
        }
        content.enumerateHierarchy { n, _ in n.light = nil; n.camera = nil }
        let (a, b) = content.boundingBox
        let lo = SIMD3<Float>(Float(a.x), Float(a.y), Float(a.z))
        let hi = SIMD3<Float>(Float(b.x), Float(b.y), Float(b.z))
        let size = hi - lo
        let k: Float = 0.3 / max(0.001, max(size.x, max(size.y, size.z)))
        content.simdPosition = -(lo + hi) / 2 * k
        content.simdScale = SIMD3(repeating: k)
        let holder = SCNNode()
        holder.addChildNode(content)
        return holder
    }

    static func pieces(_ p: ImportedPlacement) -> [ItemPiece] {
        guard let proto = cache[p.modelPath] else { return [] }
        func placed(mirror: Bool) -> SCNNode {
            let n = SCNNode()
            let model = proto.clone()
            n.addChildNode(model)
            let o = SIMD3<Float>(p.offset.count == 3 ? p.offset[0] : 0, p.offset.count == 3 ? p.offset[1] : 0, p.offset.count == 3 ? p.offset[2] : 0)
            let rDeg: SIMD3<Float> = p.rotation.count == 3 ? SIMD3<Float>(p.rotation[0], p.rotation[1], p.rotation[2]) : SIMD3<Float>(0, 0, 0)
            let r: SIMD3<Float> = rDeg * (Float.pi / 180)
            n.simdPosition = mirror ? SIMD3(-o.x, o.y, o.z) : o
            n.simdEulerAngles = mirror ? SIMD3(r.x, -r.y, -r.z) : r
            n.simdScale = SIMD3(mirror ? -p.scale : p.scale, p.scale, p.scale)
            return n
        }
        var out = [ItemPiece(socket: p.socket, node: placed(mirror: false))]
        if p.mirrored && p.socket.mirrored != p.socket {
            out.append(ItemPiece(socket: p.socket.mirrored, node: placed(mirror: true)))
        }
        return out
    }
}
