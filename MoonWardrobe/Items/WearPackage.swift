import Foundation
import ZIPFoundation

/// `.moonwear`：可分享的单品包（zip）。
/// ```
/// manifest.json  {"format":"moonwardrobe.item","version":1,"id","name","slot","socket",
///                 "offset":[x,y,z],"rotation":[deg],"scale","mirrored","tags":[…],"model":"model.glb"}
/// model.glb      （或 .gltf + 贴图 / .fbx / .usdz / .obj）
/// ```
/// Moon Studio 导出的 GLB、Tripo 生成的模型都可以直接导入成单品。
struct WearManifest: Codable, Equatable {
    static let formatID = "moonwardrobe.item"
    var format = WearManifest.formatID
    var version = 1
    var id: String
    var name: String
    var slot: Slot
    var socket: Socket
    var offset: [Float] = [0, 0, 0]
    var rotation: [Float] = [0, 0, 0]
    var scale: Float = 1
    var mirrored: Bool = false
    var tags: [StyleTag] = []
    var model: String
}

enum WearPackageError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let s): return s }
    }
}

@MainActor
enum WearPackage {
    /// 每个槽位的默认挂点与偏移（导入裸模型时用）。
    static func defaultPlacement(for slot: Slot, metrics m: RigMetrics = .standard) -> (socket: Socket, offset: [Float], mirrored: Bool) {
        switch slot {
        case .hair, .hat: return (.head, [0, m.headSize * 0.85, -0.02], false)
        case .face: return (.head, [0, m.headSize * 0.55, m.headSize * 0.45], false)
        case .top, .outer, .dress: return (.spine, [0, m.torso * 0.45, 0], false)
        case .bottom: return (.hips, [0, -0.15, 0], false)
        case .shoes: return (.footL, [0, -0.02, 0.05], true)
        case .accessory: return (.spine, [0, m.torso * 0.9, 0.08], false)
        case .back: return (.spine, [0, m.torso * 0.6, -0.2], false)
        case .hand: return (.handR, [0, -0.05, 0.03], false)
        }
    }

    static func defaultScale(for slot: Slot) -> Float {
        switch slot {
        case .top, .outer, .back: return 2
        case .dress: return 3.2
        case .bottom: return 2.6
        case .hair, .hat: return 1.1
        case .face: return 0.6
        case .shoes: return 0.85
        case .accessory: return 0.8
        case .hand: return 1.2
        }
    }

    /// 导入 `.moonwear`；模型和清单放进 Documents/Wardrobe/<id>/。
    static func importPackage(_ url: URL) throws -> ItemDef {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let staging = FileManager.default.temporaryDirectory.appending(path: "wear-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: staging) }
        try FileManager.default.unzipItem(at: url, to: staging)
        let manifestURL = try findManifest(in: staging)
        let manifest: WearManifest
        do {
            manifest = try JSONDecoder().decode(WearManifest.self, from: Data(contentsOf: manifestURL))
        } catch {
            throw WearPackageError.invalid("manifest.json 无法读取：\(error.localizedDescription)")
        }
        guard manifest.format == WearManifest.formatID else { throw WearPackageError.invalid("不是 Moon Wardrobe 单品包") }
        guard manifest.version <= 1 else { throw WearPackageError.invalid("单品包版本过新（v\(manifest.version)），请更新 App") }
        let base = manifestURL.deletingLastPathComponent()
        let model = base.appending(path: manifest.model)
        guard FileManager.default.fileExists(atPath: model.path) else { throw WearPackageError.invalid("包里找不到模型 \(manifest.model)") }

        let id = "import." + sanitize(manifest.id)
        let folder = "Wardrobe/\(sanitize(manifest.id))"
        let dest = URL.documentsDirectory.appending(path: folder, directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: base, to: dest)
        return ItemDef(id: id, name: manifest.name, slot: manifest.slot, tags: manifest.tags, price: 0, variants: [],
                       builder: nil,
                       imported: ImportedPlacement(modelPath: "\(folder)/\(manifest.model)", socket: manifest.socket,
                                                   offset: manifest.offset, rotation: manifest.rotation,
                                                   scale: manifest.scale, mirrored: manifest.mirrored))
    }

    /// 导入裸模型（GLB / FBX / zip …）作为单品，使用该槽位的默认摆放。
    static func importModel(_ url: URL, name: String, slot: Slot) throws -> ItemDef {
        let modelURL = try ModelLoader.importFile(url, into: "Wardrobe")
        let rel = String(modelURL.path.dropFirst(URL.documentsDirectory.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let d = defaultPlacement(for: slot)
        let id = "import." + modelURL.deletingLastPathComponent().lastPathComponent.prefix(8).lowercased()
        return ItemDef(id: id, name: name, slot: slot, tags: [], price: 0, variants: [], builder: nil,
                       imported: ImportedPlacement(modelPath: rel, socket: d.socket, offset: d.offset, rotation: [0, 0, 0],
                                                   scale: defaultScale(for: slot), mirrored: d.mirrored))
    }

    /// 把一个导入单品（含调好的摆放）打包成 `.moonwear` 分享。
    static func export(_ item: ItemDef) throws -> URL {
        guard let p = item.imported else { throw WearPackageError.invalid("内置单品不能导出") }
        let src = ImportedItems.url(p.modelPath)
        let dir = FileManager.default.temporaryDirectory.appending(path: "wear-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // 模型所在文件夹整个带上（glTF 可能有外部贴图）
        let folder = src.deletingLastPathComponent()
        for f in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where f.lastPathComponent != "manifest.json" {
            try FileManager.default.copyItem(at: f, to: dir.appending(path: f.lastPathComponent))
        }
        let manifest = WearManifest(id: String(item.id.replacingOccurrences(of: "import.", with: "")), name: item.name, slot: item.slot,
                                    socket: p.socket, offset: p.offset, rotation: p.rotation, scale: p.scale, mirrored: p.mirrored,
                                    tags: item.tags, model: src.lastPathComponent)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(manifest).write(to: dir.appending(path: "manifest.json"))
        let out = FileManager.default.temporaryDirectory.appending(path: "\(sanitize(item.name)).moonwear")
        try? FileManager.default.removeItem(at: out)
        try FileManager.default.zipItem(at: dir, to: out, shouldKeepParent: false)
        try? FileManager.default.removeItem(at: dir)
        return out
    }

    private static func findManifest(in dir: URL) throws -> URL {
        if let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) {
            for case let u as URL in e where u.lastPathComponent == "manifest.json" && !u.path.contains("__MACOSX") { return u }
        }
        throw WearPackageError.invalid("包里没有 manifest.json")
    }

    static func sanitize(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let t = String(s.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        return t.isEmpty ? UUID().uuidString : t
    }
}
