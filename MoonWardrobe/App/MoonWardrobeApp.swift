import SwiftUI

@main
struct MoonWardrobeApp: App {
    @State private var game = GameState()
    @State private var stage = Stage()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(game)
                .environment(stage)
                .task {
                    await stage.rebuild(choice: game.save.avatar, outfit: game.save.outfit, catalog: game.catalog)
                }
                .onOpenURL { url in Opener.open(url, game: game, stage: stage) }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("换装", systemImage: "tshirt") { DressView() }
            Tab("挑战", systemImage: "trophy") { ChallengeView() }
            Tab("拍照", systemImage: "camera") { PhotoView() }
            Tab("设置", systemImage: "gearshape") { SettingsView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

/// 从「文件」或其他 App 打开 .moonwear / .moonmove / 模型。
@MainActor
enum Opener {
    static func open(_ url: URL, game: GameState, stage: Stage) {
        do {
            switch url.pathExtension.lowercased() {
            case "moonwear":
                let item = try WearPackage.importPackage(url)
                game.addImported(item)
                game.wear(item, variant: 0)
            case "moonmove", "moonmoves":
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                for m in try MoveLibrary.parse(Data(contentsOf: url)) { try MoveLibrary.save(m) }
                return
            default:
                let model = try ModelLoader.importFile(url, into: "Avatars")
                game.save.avatar.importedModel = String(model.path.dropFirst(URL.documentsDirectory.path.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                game.persist()
            }
            Task { await stage.rebuild(choice: game.save.avatar, outfit: game.save.outfit, catalog: game.catalog) }
        } catch {
            stage.avatarError = error.localizedDescription
        }
    }
}
