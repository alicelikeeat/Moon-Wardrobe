import Foundation
import Observation

/// 选中的一件：单品 + 配色。
struct Selection: Codable, Equatable, Hashable {
    var itemID: String
    var variant: Int = 0
}

/// 一整套搭配。
struct Outfit: Codable, Equatable {
    var items: [Slot: Selection] = [:]

    /// 穿上，自动脱掉冲突槽位（连衣裙 ↔ 上衣 / 下装）。
    mutating func put(_ item: ItemDef, variant: Int = 0) {
        for c in item.slot.conflicts { items[c] = nil }
        items[item.slot] = Selection(itemID: item.id, variant: variant)
    }

    mutating func remove(_ slot: Slot) { items[slot] = nil }

    func isWearing(_ id: String) -> Bool { items.values.contains { $0.itemID == id } }

    /// 随机搭配（只用已拥有的单品）。
    static func random(from catalog: Catalog, owned: Set<String>) -> Outfit {
        var o = Outfit()
        let useDress = Bool.random() && !catalog.items(in: .dress).filter { owned.contains($0.id) }.isEmpty
        for slot in Slot.allCases {
            if useDress && (slot == .top || slot == .bottom) { continue }
            if !useDress && slot == .dress { continue }
            let required: Set<Slot> = [.hair, .top, .bottom, .dress, .shoes]
            if !required.contains(slot) && Double.random(in: 0...1) < 0.55 { continue }
            let options = catalog.items(in: slot).filter { owned.contains($0.id) }
            if let pick = options.randomElement() {
                o.put(pick, variant: Int.random(in: 0..<max(1, pick.variants.count)))
            }
        }
        return o
    }

    static let starter = Outfit(items: [
        .hair: Selection(itemID: "hair.bob", variant: 1),
        .top: Selection(itemID: "top.tee", variant: 0),
        .bottom: Selection(itemID: "bottom.jeans", variant: 0),
        .shoes: Selection(itemID: "shoes.sneakers", variant: 0),
    ])
}

/// 角色外观：程序化身体，或导入的模型（Moon Studio / Tripo / Mixamo 等人形模型）。
struct AvatarChoice: Codable, Equatable {
    var preset: BodyPreset = .standard
    var skin: SkinTone = .light
    /// 导入的人形模型（相对 Documents）；nil = 程序化身体
    var importedModel: String?
}

/// 存档（Documents/wardrobe-save.json）。
struct SaveData: Codable, Equatable {
    var coins: Int = 300
    var owned: Set<String> = BuiltInItems.starterIDs
    var outfit: Outfit = .starter
    var saved: [Outfit?] = [nil, nil, nil]
    var avatar = AvatarChoice()
    var imported: [ItemDef] = []
    /// 挑战 ID → 最好星数
    var stars: [String: Int] = [:]
}

@MainActor
@Observable
final class GameState {
    var save: SaveData
    @ObservationIgnored let storeURL: URL

    init(storeURL: URL = URL.documentsDirectory.appending(path: "wardrobe-save.json")) {
        self.storeURL = storeURL
        if let data = try? Data(contentsOf: storeURL), let s = try? JSONDecoder().decode(SaveData.self, from: data) {
            save = s
        } else {
            save = SaveData()
        }
    }

    var catalog: Catalog { Catalog.merged(with: save.imported) }

    func persist() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        try? enc.encode(save).write(to: storeURL, options: .atomic)
    }

    func owns(_ item: ItemDef) -> Bool { item.imported != nil || save.owned.contains(item.id) }

    var ownedIDs: Set<String> { save.owned.union(save.imported.map(\.id)) }

    /// 购买；钱不够返回 false。
    @discardableResult
    func buy(_ item: ItemDef) -> Bool {
        guard !owns(item), save.coins >= item.price else { return false }
        save.coins -= item.price
        save.owned.insert(item.id)
        persist()
        return true
    }

    func wear(_ item: ItemDef, variant: Int) {
        guard owns(item) else { return }
        save.outfit.put(item, variant: variant)
        persist()
    }

    func takeOff(_ slot: Slot) {
        save.outfit.remove(slot)
        persist()
    }

    func randomize() {
        save.outfit = Outfit.random(from: catalog, owned: ownedIDs)
        persist()
    }

    func clear() {
        save.outfit = Outfit()
        persist()
    }

    func store(slot i: Int) {
        guard save.saved.indices.contains(i) else { return }
        save.saved[i] = save.outfit
        persist()
    }

    func restore(slot i: Int) {
        guard save.saved.indices.contains(i), let o = save.saved[i] else { return }
        save.outfit = o
        persist()
    }

    /// 挑战结算：记录最好成绩并发金币（只发超出上次最好成绩的部分）。
    @discardableResult
    func record(challenge id: String, stars: Int) -> Int {
        let best = save.stars[id] ?? 0
        guard stars > best else { return 0 }
        let reward = (stars - best) * Challenge.coinsPerStar
        save.stars[id] = stars
        save.coins += reward
        persist()
        return reward
    }

    func addImported(_ item: ItemDef) {
        save.imported.removeAll { $0.id == item.id }
        save.imported.append(item)
        persist()
    }

    func removeImported(_ id: String) {
        guard let item = save.imported.first(where: { $0.id == id }) else { return }
        save.imported.removeAll { $0.id == id }
        if let p = item.imported { try? FileManager.default.removeItem(at: ImportedItems.url(p.modelPath).deletingLastPathComponent()) }
        if let s = save.outfit.items[item.slot], s.itemID == id { save.outfit.remove(item.slot) }
        persist()
    }
}
