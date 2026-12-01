import Foundation
import simd

/// 拍照 / 走秀用的姿势与动作。
/// 来源：内置定格姿势、Moon Action 的待机 / 胜利动作（同一套 Moon Rig，直接通用）、
/// 以及玩家从 Moon Studio 导入的 .moonmove。
struct PoseEntry: Identifiable {
    let id: String
    let name: String
    let icon: String
    let move: MAMove
    /// true = 循环播放的动作；false = 定格
    let animated: Bool
}

@MainActor
enum Poses {
    private static func still(_ id: String, _ name: String, _ icon: String, _ pose: [MAJoint: SIMD3<Float>],
                              body: SIMD3<Float>? = nil, rot: SIMD3<Float>? = nil) -> PoseEntry {
        var full = MoonRig.relaxed
        for (k, v) in pose { full[k] = v }
        let move = MAMove(id: id, name: name, category: .other, keys: [
            MAKey(t: 0.35, ease: .inOut, pose: full, body: body ?? .zero, rot: rot ?? .zero),
            MAKey(t: 10, ease: .linear, pose: full, body: body ?? .zero, rot: rot ?? .zero),
        ])
        return PoseEntry(id: id, name: name, icon: icon, move: move, animated: false)
    }

    /// 内置定格姿势（原创）。约定：x 前后摆、z 侧抬；左侧 +z 外展，右侧 −z 外展。
    static let stills: [PoseEntry] = [
        still("stand", "站好", "figure.stand", [:]),
        still("wave", "打招呼", "hand.wave", [.shoulderR: [-0.2, 0, -2.6], .elbowR: [-1.3, 0, 0], .head: [0.05, -0.15, 0.08]]),
        still("hips", "叉腰", "figure.arms.open", [.shoulderL: [0.15, 0, 0.75], .elbowL: [-1.9, 0.0, 0], .shoulderR: [0.15, 0, -0.75],
                                                   .elbowR: [-1.9, 0, 0], .hipL: [0, 0, 0.12], .hipR: [0, 0, -0.04], .head: [0, 0, -0.08]]),
        still("peace", "比耶", "hand.raised.fingers.spread", [.shoulderR: [-2.3, 0, -0.35], .elbowR: [-1.5, 0, 0], .head: [0.05, 0, -0.12],
                                                             .spine: [0, 0, 0.05], .hipL: [-0.1, 0, 0.05], .kneeL: [0.25, 0, 0]]),
        still("cute", "卖萌", "heart", [.shoulderL: [-1.9, 0, 0.5], .elbowL: [-2.0, 0, 0], .shoulderR: [-1.9, 0, -0.5], .elbowR: [-2.0, 0, 0],
                                         .head: [0.1, 0, 0.18], .kneeL: [0.3, 0, 0], .hipL: [-0.15, 0, 0.1]]),
        still("cool", "插兜酷站", "sunglasses", [.shoulderL: [0.25, 0, 0.18], .elbowL: [-0.5, 0, 0], .shoulderR: [0.25, 0, -0.18],
                                                  .elbowR: [-0.5, 0, 0], .spine: [-0.05, 0.25, 0], .head: [0.05, -0.35, 0],
                                                  .hipR: [0, 0, -0.12], .kneeL: [0.15, 0, 0]], rot: [0, 0.25, 0]),
        still("model", "模特步", "figure.walk", [.hipL: [-0.35, 0, 0.0], .kneeL: [0.2, 0, 0], .hipR: [0.15, 0, -0.02],
                                                 .shoulderL: [0.3, 0, 0.15], .shoulderR: [-0.3, 0, -0.15], .elbowR: [-0.3, 0, 0],
                                                 .head: [0, 0.15, 0]], rot: [0, -0.2, 0]),
        still("star", "闪耀", "star", [.shoulderL: [-0.3, 0, 2.4], .elbowL: [-0.1, 0, 0], .shoulderR: [-0.3, 0, -2.4], .elbowR: [-0.1, 0, 0],
                                       .hipL: [0, 0, 0.35], .hipR: [0, 0, -0.35], .head: [-0.15, 0, 0]], body: [0, 0.03, 0]),
        still("think", "思考", "lightbulb", [.shoulderR: [-1.2, 0, -0.2], .elbowR: [-2.4, 0, 0], .shoulderL: [-0.5, 0, 0.4], .elbowL: [-1.6, 0, 0],
                                              .head: [0.15, 0.2, 0.15]]),
        still("sit", "蹲下", "figure.seated.side", [.hipL: [-1.6, 0, 0.2], .kneeL: [2.2, 0, 0], .hipR: [-1.6, 0, -0.2], .kneeR: [2.2, 0, 0],
                                                    .spine: [0.35, 0, 0], .shoulderL: [-0.9, 0, 0.2], .shoulderR: [-0.9, 0, -0.2],
                                                    .elbowL: [-0.6, 0, 0], .elbowR: [-0.6, 0, 0], .head: [-0.25, 0, 0]],
              body: [0, -0.52, 0.05]),
    ]

    /// Moon Action 的待机 / 胜利动作（来自内置 MoonActionPresets.moonmoves）。
    static var actionMoves: [PoseEntry] {
        MovePresets.moves
            .filter { $0.category == .idle || $0.category == .victory }
            .map { m in
                PoseEntry(id: "ma." + m.id, name: displayName(m), icon: m.category == .victory ? "trophy" : "figure.dance",
                          move: m, animated: true)
            }
    }

    /// 玩家从 Moon Studio 导入的招式。
    static var customMoves: [PoseEntry] {
        MoveLibrary.load().map { PoseEntry(id: "custom." + $0.id, name: $0.name, icon: "sparkles", move: $0, animated: true) }
    }

    static var all: [PoseEntry] {
        stills + actionMoves + customMoves + [
            // 评分动画用的别名
            PoseEntry(id: "victory", name: "胜利", icon: "trophy",
                      move: MovePresets.moves.first { $0.id == "victoryTwirl" } ?? stills[7].move, animated: true),
        ]
    }

    private static let names: [String: String] = [
        "idleBeckon": "招手", "idleCrossArms": "抱臂", "idleFistPound": "击掌", "idleHairFlip": "甩发", "idleHandOnHip": "叉腰站",
        "idleNeckRoll": "转脖子", "idlePowerFlex": "秀肌肉", "idleShadowBox": "空拳", "idleStretch": "伸懒腰", "idleTwirlPose": "转身摆拍",
        "victoryBurst": "爆发", "victoryCrossArms": "抱臂胜利", "victoryHairFlip": "胜利甩发", "victoryKick": "胜利踢腿",
        "victoryMeditate": "冥想", "victoryPoint": "指向你", "victorySalute": "敬礼", "victorySkyPunch": "冲天拳",
        "victoryTurnAway": "潇洒转身", "victoryTwirl": "旋转", "victory": "胜利",
    ]

    static func displayName(_ m: MAMove) -> String { names[m.id] ?? m.name }
}
