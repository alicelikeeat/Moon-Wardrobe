import Foundation
import UIKit

/// 衣服槽位。
enum Slot: String, CaseIterable, Codable, Identifiable {
    case hair, top, bottom, dress, outer, shoes, hat, face, accessory, back, hand
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hair: return "发型"
        case .top: return "上衣"
        case .bottom: return "下装"
        case .dress: return "连衣裙"
        case .outer: return "外套"
        case .shoes: return "鞋子"
        case .hat: return "帽饰"
        case .face: return "眼镜"
        case .accessory: return "配饰"
        case .back: return "背饰"
        case .hand: return "手持"
        }
    }
    var icon: String {
        switch self {
        case .hair: return "comb"
        case .top: return "tshirt"
        case .bottom: return "figure.walk"
        case .dress: return "figure.stand.dress"
        case .outer: return "jacket"
        case .shoes: return "shoe"
        case .hat: return "crown"
        case .face: return "eyeglasses"
        case .accessory: return "sparkles"
        case .back: return "bird"
        case .hand: return "hand.raised"
        }
    }
    /// 穿上这个槽位时要脱掉的槽位（连衣裙 ↔ 上衣 + 下装）。
    var conflicts: [Slot] {
        switch self {
        case .dress: return [.top, .bottom]
        case .top, .bottom: return [.dress]
        default: return []
        }
    }
}

/// 风格标签：挑战按标签打分。
enum StyleTag: String, CaseIterable, Codable, Identifiable {
    case cute, cool, elegant, sporty, street, fantasy, casual, gothic, summer, winter
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cute: return "可爱"
        case .cool: return "酷"
        case .elegant: return "优雅"
        case .sporty: return "运动"
        case .street: return "街头"
        case .fantasy: return "幻想"
        case .casual: return "休闲"
        case .gothic: return "暗黑"
        case .summer: return "夏日"
        case .winter: return "冬日"
        }
    }
}

/// 一件衣服的配色（主色 + 点缀色）。
struct ItemPalette: Equatable, Codable {
    var main: UInt32
    var accent: UInt32
    var mainColor: UIColor { UIColor(hex: main) }
    var accentColor: UIColor { UIColor(hex: accent) }
}

/// 衣柜里的一件单品。内置单品由 ItemFactory 按 `builder` 生成；导入单品带模型文件。
struct ItemDef: Identifiable, Equatable, Codable {
    var id: String
    var name: String
    var slot: Slot
    var tags: [StyleTag]
    var price: Int
    var variants: [ItemPalette]
    /// 内置生成器名（ItemFactory），导入单品为 nil
    var builder: String?
    /// 导入单品：模型文件（相对 Documents）与挂点设置
    var imported: ImportedPlacement?

    func palette(_ variant: Int) -> ItemPalette {
        variants.isEmpty ? ItemPalette(main: 0xCCCCCC, accent: 0x888888) : variants[max(0, min(variant, variants.count - 1))]
    }
}

/// 导入单品的挂点、偏移、旋转、缩放。
struct ImportedPlacement: Equatable, Codable {
    var modelPath: String
    var socket: Socket
    var offset: [Float] = [0, 0, 0]
    var rotation: [Float] = [0, 0, 0]   // 度
    var scale: Float = 1
    /// 左右对称的单品（鞋、手环）在另一侧也挂一份
    var mirrored: Bool = false
}
