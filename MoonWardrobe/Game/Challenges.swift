import Foundation
import UIKit
import simd

/// 主题搭配挑战。
struct Challenge: Identifiable, Equatable {
    static let coinsPerStar = 50

    let id: String
    let title: String
    let brief: String
    let icon: String
    /// 主题风格（命中越多分越高）
    let tags: [StyleTag]
    /// 主题色（衣服主色接近这些颜色加分）
    let colors: [UInt32]
    /// 必须穿的槽位
    let required: [Slot]

    struct Score: Equatable {
        var style: Int      // 0...60
        var color: Int      // 0...25
        var complete: Int   // 0...15
        var total: Int { style + color + complete }
        var stars: Int { total >= 90 ? 3 : total >= 75 ? 2 : total >= 60 ? 1 : 0 }
        var comment: String {
            switch stars {
            case 3: return "完美！评委全体起立 👏"
            case 2: return "很有感觉，再贴近主题一点就满分"
            case 1: return "及格了，试试更符合主题的单品"
            default: return "和主题不太搭，看看提示的风格标签"
            }
        }
    }

    func score(_ outfit: Outfit, catalog: Catalog) -> Score {
        let worn = outfit.items.compactMap { slot, sel in catalog.item(sel.itemID).map { ($0, sel.variant) } }
        guard !worn.isEmpty else { return Score(style: 0, color: 0, complete: 0) }

        // 风格：每件衣服与主题标签的重合度，按件数平均；穿得多且都对题才满分
        let want = Set(tags)
        let perItem = worn.map { item, _ -> Double in
            let hit = Set(item.tags).intersection(want).count
            return hit == 0 ? 0 : min(1, 0.6 + 0.4 * Double(hit) / Double(min(2, want.count)))
        }
        let avg = perItem.reduce(0, +) / Double(perItem.count)
        let depth = min(1, Double(worn.count) / 5)
        let style = Int((60 * avg * (0.7 + 0.3 * depth)).rounded())

        // 配色：每件主色到最近主题色的距离
        let palette = colors.map(Self.rgb)
        let colorFit = worn.map { item, v -> Double in
            let c = Self.rgb(item.palette(v).main)
            let d = palette.map { simd_distance(c, $0) }.min() ?? 1
            return max(0, 1 - d / 0.55)
        }
        let color = Int((25 * colorFit.reduce(0, +) / Double(colorFit.count)).rounded())

        // 完整度：必选槽位
        let have = Set(outfit.items.keys)
        let covered = required.filter { slot in
            have.contains(slot) || (slot == .top || slot == .bottom) && have.contains(.dress)
        }.count
        let complete = required.isEmpty ? 15 : Int((15 * Double(covered) / Double(required.count)).rounded())
        return Score(style: style, color: color, complete: complete)
    }

    static func rgb(_ hex: UInt32) -> SIMD3<Double> {
        SIMD3(Double((hex >> 16) & 0xFF), Double((hex >> 8) & 0xFF), Double(hex & 0xFF)) / 255
    }

    static let all: [Challenge] = [
        Challenge(id: "beach", title: "海边假日", brief: "阳光、海浪和冰饮。清爽亮色最合适。", icon: "sun.max",
                  tags: [.summer, .casual, .cute], colors: [0xFFE5A5, 0x8EC9F0, 0xFFFFFF, 0xF6A5C0], required: [.hair, .top, .bottom, .shoes]),
        Challenge(id: "ball", title: "皇家舞会", brief: "今晚的主角是你。闪耀、优雅、华丽。", icon: "crown",
                  tags: [.elegant, .fantasy], colors: [0x22223B, 0xF2C14E, 0xC9184A, 0xE0C3FC], required: [.hair, .dress, .shoes]),
        Challenge(id: "street", title: "街拍达人", brief: "潮流街头，酷一点、帅一点。", icon: "camera",
                  tags: [.street, .cool], colors: [0x111111, 0x9AA0A6, 0xE63946, 0x606C38], required: [.hair, .top, .bottom, .shoes]),
        Challenge(id: "gym", title: "晨跑打卡", brief: "活力满满的运动风。", icon: "figure.run",
                  tags: [.sporty, .casual], colors: [0xFFFFFF, 0x2F3E46, 0x4CC9F0, 0xFF5D8F], required: [.hair, .top, .bottom, .shoes]),
        Challenge(id: "snow", title: "初雪约会", brief: "暖暖的冬日，记得围巾和帽子。", icon: "snowflake",
                  tags: [.winter, .cute, .casual], colors: [0xF2E8CF, 0xE63946, 0xF1FAEE, 0xA26769], required: [.hair, .top, .bottom, .shoes, .outer]),
        Challenge(id: "night", title: "午夜古堡", brief: "暗黑哥特，神秘又迷人。", icon: "moon.stars",
                  tags: [.gothic, .fantasy, .elegant], colors: [0x1A1A1D, 0x6F2232, 0x2D0B3A, 0x111111], required: [.hair, .shoes]),
        Challenge(id: "fairy", title: "森林精灵", brief: "花瓣、翅膀和魔法。", icon: "leaf",
                  tags: [.fantasy, .cute], colors: [0xB8F2E6, 0xCAFFBF, 0xFFC6FF, 0x80FFDB], required: [.hair, .back]),
        Challenge(id: "office", title: "面试日", brief: "得体干练，留下好印象。", icon: "briefcase",
                  tags: [.elegant, .cool], colors: [0x2B2D42, 0x111111, 0xF8F9FA, 0xC2A878], required: [.hair, .top, .bottom, .shoes]),
        Challenge(id: "party", title: "生日派对", brief: "甜甜的派对造型，越可爱越好。", icon: "birthday.cake",
                  tags: [.cute], colors: [0xF6A5C0, 0xFFD60A, 0xFFFFFF, 0xC77DFF], required: [.hair, .shoes]),
        Challenge(id: "festival", title: "音乐节", brief: "夏夜音乐节，个性和清凉兼得。", icon: "music.note",
                  tags: [.summer, .street, .cool], colors: [0xFF7F50, 0x111111, 0xE9C46A, 0x4CC9F0], required: [.hair, .top, .bottom]),
    ]
}
