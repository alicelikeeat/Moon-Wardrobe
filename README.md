# Moon Wardrobe

iOS 26 原生换装游戏（SwiftUI + SceneKit + Liquid Glass），与 **Moon Studio**（模型管理 / 编辑）和 **Moon Action**（格斗）共用同一套 Moon Rig 骨架和模型格式。

A native iOS 26 dress-up game that shares its rig and file formats with Moon Studio and Moon Action.

## 通用格式 / Shared formats
| 文件 | 用途 |
|---|---|
| GLB / glTF / FBX / zip（含 Tripo、Mixamo） | 导入为角色或单品 |
| `.moonmove` / `.moonmoves` | Moon Studio 做的动作，拍照页播放 |
| `.moonwear` | 单品包：`manifest.json` + 模型（格式见 `MoonWardrobe/Items/WearPackage.swift`） |

## 构建 / Build
```
brew install xcodegen
xcodegen generate
open MoonWardrobe.xcodeproj
```
GitHub Actions（macOS 26）跑测试并发布未签名 IPA 到 Releases。
