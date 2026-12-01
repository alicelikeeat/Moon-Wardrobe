import SwiftUI
import UniformTypeIdentifiers

/// 角色与导入：体型、肤色、导入通用人形模型、导入单品 / 招式。
struct SettingsView: View {
    @Environment(GameState.self) private var game
    @Environment(Stage.self) private var stage
    @State private var picker: PickerKind?
    @State private var newItemSlot: Slot = .hat
    @State private var error: String?
    @State private var info: String?
    @State private var editing: ItemDef?
    @State private var busy = false

    enum PickerKind: String, Identifiable {
        case avatar, item, wear, moves
        var id: String { rawValue }
        var types: [UTType] {
            let models = ["glb", "gltf", "fbx", "usdz", "obj", "zip"].compactMap { UTType(filenameExtension: $0) } + [.zip, .data]
            switch self {
            case .avatar, .item: return models
            case .wear: return [UTType(filenameExtension: "moonwear") ?? .zip, .zip, .data]
            case .moves: return [UTType(filenameExtension: "moonmove") ?? .json, UTType(filenameExtension: "moonmoves") ?? .json, .json, .data]
            }
        }
    }

    var body: some View {
        @Bindable var game = game
        NavigationStack {
            Form {
                Section("角色") {
                    if let path = game.save.avatar.importedModel {
                        LabeledContent("当前模型", value: (path as NSString).lastPathComponent)
                        Button("换回默认身体", systemImage: "person.crop.circle") {
                            game.save.avatar.importedModel = nil
                            rebuild()
                        }
                    } else {
                        Picker("体型", selection: $game.save.avatar.preset) {
                            ForEach(BodyPreset.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        HStack {
                            Text("肤色")
                            Spacer()
                            ForEach(SkinTone.allCases) { s in
                                Button { game.save.avatar.skin = s } label: {
                                    Circle().fill(Color(uiColor: s.color)).frame(width: 28, height: 28)
                                        .overlay(Circle().strokeBorder(game.save.avatar.skin == s ? Color.accentColor : .clear, lineWidth: 3))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Button("导入人形模型（GLB / FBX / Tripo / Mixamo）", systemImage: "figure.stand") { picker = .avatar }
                    Text("和 Moon Studio、Moon Action 通用：带人形骨骼（Mixamo / VRM / Blender 命名）的模型会自动绑定到 Moon Rig，衣服按它的骨骼长度贴合。")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("导入单品") {
                    Picker("放到槽位", selection: $newItemSlot) {
                        ForEach(Slot.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                    Button("导入 3D 模型做单品", systemImage: "cube") { picker = .item }
                    Button("导入 .moonwear 单品包", systemImage: "shippingbox") { picker = .wear }
                    ForEach(game.save.imported) { item in
                        Button { editing = item } label: {
                            LabeledContent(item.name, value: item.slot.title)
                        }
                        .swipeActions {
                            Button("删除", role: .destructive) {
                                game.removeImported(item.id)
                                redress()
                            }
                        }
                    }
                }

                Section("动作") {
                    Button("导入 Moon Studio 招式（.moonmove / .moonmoves）", systemImage: "figure.martial.arts") { picker = .moves }
                    LabeledContent("已导入", value: "\(MoveLibrary.load().count) 个")
                    Text("导入后在「拍照」页可以让角色做这个动作。").font(.footnote).foregroundStyle(.secondary)
                }

                Section("关于") {
                    LabeledContent("版本", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                    LabeledContent("单品", value: "\(game.catalog.items.count) 件 · 已拥有 \(game.ownedIDs.count)")
                }
            }
            .navigationTitle("设置")
            .disabled(busy)
            .overlay { if busy || stage.loadingAvatar { ProgressView().controlSize(.large).padding(30).glassEffect(.regular, in: .rect(cornerRadius: 20)) } }
            .onChange(of: game.save.avatar) { _, _ in game.persist(); rebuild() }
            .sheet(item: $picker) { kind in
                DocumentPicker(types: kind.types) { url in handle(url, kind: kind) }
                    .ignoresSafeArea()
            }
            .sheet(item: $editing) { item in
                PlacementEditor(item: item)
            }
            .alert("出错了", isPresented: Binding(get: { error != nil || stage.avatarError != nil },
                                                set: { if !$0 { error = nil; stage.avatarError = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(error ?? stage.avatarError ?? "") }
            .alert("完成", isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(info ?? "") }
        }
    }

    private func rebuild() {
        Task { await stage.rebuild(choice: game.save.avatar, outfit: game.save.outfit, catalog: game.catalog) }
    }

    private func redress() {
        Task { await stage.dress(game.save.outfit, catalog: game.catalog) }
    }

    private func handle(_ url: URL, kind: PickerKind) {
        busy = true
        defer { busy = false }
        do {
            switch kind {
            case .avatar:
                let model = try ModelLoader.importFile(url, into: "Avatars")
                let rel = String(model.path.dropFirst(URL.documentsDirectory.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                game.save.avatar.importedModel = rel
            case .item:
                let name = url.deletingPathExtension().lastPathComponent
                let item = try WearPackage.importModel(url, name: name, slot: newItemSlot)
                game.addImported(item)
                game.wear(item, variant: 0)
                redress()
                editing = item
            case .wear:
                let item = try WearPackage.importPackage(url)
                game.addImported(item)
                game.wear(item, variant: 0)
                redress()
                info = "已导入「\(item.name)」并穿上"
            case .moves:
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let moves = try MoveLibrary.parse(Data(contentsOf: url))
                for m in moves { try MoveLibrary.save(m) }
                info = "导入了 \(moves.count) 个动作，去「拍照」页看看"
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// 调整导入单品的挂点 / 位置 / 旋转 / 大小，并可导出为 .moonwear。
struct PlacementEditor: View {
    @Environment(GameState.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.dismiss) private var dismiss
    @State var item: ItemDef
    @State private var exported: URL?

    var body: some View {
        NavigationStack {
            Form {
                if item.imported != nil {
                    Section {
                        TextField("名称", text: $item.name)
                        Picker("槽位", selection: $item.slot) { ForEach(Slot.allCases) { Text($0.title).tag($0) } }
                        Picker("挂在", selection: binding(\.socket)) { ForEach(Socket.allCases) { Text($0.title).tag($0) } }
                        Toggle("左右各一个", isOn: binding(\.mirrored))
                    }
                    Section("位置（米）") {
                        axis("左右", index: 0, path: \.offset, range: -0.6...0.6)
                        axis("上下", index: 1, path: \.offset, range: -0.8...0.8)
                        axis("前后", index: 2, path: \.offset, range: -0.6...0.6)
                    }
                    Section("旋转（度）") {
                        axis("俯仰", index: 0, path: \.rotation, range: -180...180)
                        axis("转向", index: 1, path: \.rotation, range: -180...180)
                        axis("侧倾", index: 2, path: \.rotation, range: -180...180)
                    }
                    Section("大小") {
                        Slider(value: binding(\.scale), in: 0.1...5) { Text("缩放") }
                        Text(String(format: "%.2f×", item.imported!.scale)).font(.caption.monospacedDigit())
                    }
                    Section("风格标签") {
                        ForEach(StyleTag.allCases) { t in
                            Toggle(t.title, isOn: Binding(get: { item.tags.contains(t) },
                                                          set: { on in if on { item.tags.append(t) } else { item.tags.removeAll { $0 == t } } }))
                        }
                    }
                    Section {
                        Button("导出 .moonwear 分享", systemImage: "square.and.arrow.up") { exported = try? WearPackage.export(item) }
                        if let exported { ShareLink(item: exported) { Label("分享 \(exported.lastPathComponent)", systemImage: "paperplane") } }
                    }
                }
            }
            .navigationTitle("调整单品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .onChange(of: item) { _, new in
                game.addImported(new)
                game.wear(new, variant: 0)
                Task { await stage.dress(game.save.outfit, catalog: game.catalog) }
            }
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }

    private func binding<T>(_ kp: WritableKeyPath<ImportedPlacement, T>) -> Binding<T> {
        Binding(get: { item.imported![keyPath: kp] }, set: { item.imported![keyPath: kp] = $0 })
    }

    private func axis(_ title: String, index: Int, path: WritableKeyPath<ImportedPlacement, [Float]>, range: ClosedRange<Float>) -> some View {
        HStack {
            Text(title).frame(width: 40, alignment: .leading)
            Slider(value: Binding(get: { item.imported![keyPath: path][index] },
                                  set: { item.imported![keyPath: path][index] = $0 }), in: range)
            Text(String(format: "%.2f", item.imported![keyPath: path][index])).font(.caption.monospacedDigit()).frame(width: 52)
        }
    }
}

/// UIDocumentPicker（以副本方式打开，避免「打开」按钮无响应的问题）。
struct DocumentPicker: UIViewControllerRepresentable {
    let types: [UTType]
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        vc.allowsMultipleSelection = false
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let u = urls.first { onPick(u) }
        }
    }
}
