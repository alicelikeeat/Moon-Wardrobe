import Foundation
import SceneKit
import SceneKit.ModelIO
import ModelIO
import GLTFKit2
import ZIPFoundation

/// 通用模型加载（与 Moon Studio / Moon Action 相同的格式支持）：
/// GLB / glTF（含 Draco、Meshopt、WebP）、FBX（ufbx）、USDZ / USD / SCN、OBJ / STL / PLY，
/// 以及 Tripo 等工具导出的 ZIP（自动找出里面的模型）。按文件内容识别真实格式。
enum ModelLoader {
    enum LoadError: LocalizedError {
        case unsupported(String)
        case empty
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .unsupported(let ext): return "不支持的文件类型「\(ext)」。支持 GLB、glTF、FBX、USDZ、OBJ 和包含模型的 ZIP。"
            case .empty: return "文件里没有可显示的模型。"
            case .failed(let m): return m
            }
        }
    }

    static let modelExtensions = ["glb", "gltf", "fbx", "usdz", "usdc", "usda", "usd", "scn", "obj", "stl", "ply"]

    /// Draco 解码插件（GLTFKit2）只需注册一次。
    static let dracoAvailable: Bool = MoonRegisterDracoDecompressor()

    /// 按文件头判断真实扩展名（Tripo 下载的文件扩展名可能不对）。
    static func sniff(_ url: URL) -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let h = try? FileHandle(forReadingFrom: url) else { return url.pathExtension.lowercased() }
        defer { try? h.close() }
        let d = (try? h.read(upToCount: 64)) ?? Data()
        func starts(_ s: String) -> Bool { d.starts(with: Data(s.utf8)) }
        if d.starts(with: [0x50, 0x4B, 0x03, 0x04]) { return url.pathExtension.lowercased() == "usdz" ? "usdz" : "zip" }
        if starts("glTF") { return "glb" }
        if starts("Kaydara FBX Binary") { return "fbx" }
        if starts("PXR-USDC") { return "usdc" }
        return url.pathExtension.lowercased()
    }

    /// 把选中的文件复制到 App 的 Documents/<folder>/<uuid>/，返回主模型文件 URL。
    static func importFile(_ url: URL, into folder: String) throws -> URL {
        let dir = URL.documentsDirectory.appending(path: folder, directoryHint: .isDirectory).appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let kind = sniff(url)
        if kind == "zip" {
            try FileManager.default.unzipItem(at: url, to: dir)
            return try mainModel(in: dir)
        }
        guard modelExtensions.contains(kind) else { throw LoadError.unsupported(url.pathExtension) }
        let dest = dir.appending(path: url.deletingPathExtension().lastPathComponent + "." + kind)
        try FileManager.default.copyItem(at: url, to: dest)
        return dest
    }

    /// 文件夹里优先级最高的模型文件（GLB > glTF > FBX > USDZ …），同类取最大的。
    static func mainModel(in dir: URL) throws -> URL {
        var files: [URL] = []
        if let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
            for case let u as URL in e where !u.path.contains("__MACOSX") { files.append(u) }
        }
        func size(_ u: URL) -> Int { (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        for ext in modelExtensions {
            if let best = files.filter({ sniff($0) == ext || $0.pathExtension.lowercased() == ext }).max(by: { size($0) < size($1) }) {
                if best.pathExtension.lowercased() != ext {
                    let renamed = best.deletingPathExtension().appendingPathExtension(ext)
                    try? FileManager.default.moveItem(at: best, to: renamed)
                    return renamed
                }
                return best
            }
        }
        throw LoadError.failed("ZIP 里没有模型文件（GLB / FBX / OBJ …）。")
    }

    static func load(_ url: URL) async throws -> SCNScene {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "glb", "gltf":
            _ = dracoAvailable
            return try await loadGLTF(url)
        case "fbx":
            return try await Task.detached(priority: .userInitiated) { try MoonFBXImporter.scene(with: url) }.value
        case "usdz", "usdc", "usda", "usd", "scn":
            return try SCNScene(url: url, options: [.checkConsistency: false, .convertToYUp: true])
        case "obj", "stl", "ply":
            let asset = MDLAsset(url: url)
            asset.loadTextures()
            guard asset.count > 0 else { throw LoadError.empty }
            return SCNScene(mdlAsset: asset)
        default:
            throw LoadError.unsupported(ext)
        }
    }

    private static func loadGLTF(_ url: URL) async throws -> SCNScene {
        try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            GLTFAsset.load(with: url, options: [:]) { _, status, asset, error, _ in
                guard !resumed else { return }
                if status == .complete, let asset {
                    resumed = true
                    let source = GLTFSCNSceneSource(asset: asset)
                    if let scene = source.defaultScene ?? source.scenes.first {
                        continuation.resume(returning: scene)
                    } else {
                        continuation.resume(throwing: LoadError.empty)
                    }
                } else if status == .error {
                    resumed = true
                    continuation.resume(throwing: LoadError.failed("glTF 解析失败：\(error?.localizedDescription ?? "未知错误")"))
                }
            }
        }
    }

    /// 整个模型（不含灯光 / 相机 / 自带动画）装进一个新节点，脚底在 y = 0、水平居中，高度缩放到 `height`。
    static func container(from scene: SCNScene, height: Float) -> SCNNode {
        let container = SCNNode()
        for child in scene.rootNode.childNodes {
            child.removeFromParentNode()
            container.addChildNode(child)
        }
        container.enumerateHierarchy { n, _ in
            n.removeAllAnimations()
            n.light = nil
            n.camera = nil
        }
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var hi = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        container.enumerateHierarchy { n, _ in
            guard n.geometry != nil else { return }
            // 蒙皮网格按骨骼算真实位置（container 此时没有父节点，骨骼「世界」坐标 = container 坐标）
            if n.skinner != nil, let pts = Skinning.points(n), !pts.isEmpty {
                for w in pts {
                    lo = simd_min(lo, w)
                    hi = simd_max(hi, w)
                }
                return
            }
            let (a, b) = n.boundingBox
            for i in 0..<8 {
                let p = SIMD3<Float>(Float(i & 1 == 0 ? a.x : b.x), Float(i & 2 == 0 ? a.y : b.y), Float(i & 4 == 0 ? a.z : b.z))
                let w = n.simdConvertPosition(p, to: container)
                lo = simd_min(lo, w)
                hi = simd_max(hi, w)
            }
        }
        let holder = SCNNode()
        guard lo.x <= hi.x else { holder.addChildNode(container); return holder }
        let k = height / max(0.001, hi.y - lo.y)
        holder.simdScale = SIMD3(repeating: k)
        let c = (lo + hi) / 2
        container.simdPosition = SIMD3(-c.x, -lo.y, -c.z)
        holder.addChildNode(container)
        return holder
    }
}
