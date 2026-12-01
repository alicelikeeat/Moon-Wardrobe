import SwiftUI
import Photos

/// 拍照页：选姿势 / 动作、换背景、拍照分享。
struct PhotoView: View {
    @Environment(Stage.self) private var stage
    @State private var selected: String = "stand"
    @State private var shot: UIImage?
    @State private var flash = false
    @State private var saveMessage: String?

    private var entries: [PoseEntry] { Poses.stills + Poses.actionMoves + Poses.customMoves }

    var body: some View {
        @Bindable var stage = stage
        NavigationStack {
            ZStack(alignment: .bottom) {
                StageView(stage: stage).ignoresSafeArea()
                Color.white.opacity(flash ? 0.85 : 0).ignoresSafeArea().allowsHitTesting(false)
                VStack(spacing: 10) {
                    backdropBar
                    poseStrip
                    Button { capture() } label: {
                        Image(systemName: "camera.fill").font(.title2).frame(width: 64, height: 64)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("拍照")
                }
                .padding(.bottom, 8)
            }
            .navigationTitle("拍照")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: Binding(get: { shot.map(Shot.init) }, set: { shot = $0?.image })) { s in
                ShotSheet(image: s.image, message: $saveMessage)
                    .presentationDetents([.medium, .large])
            }
            .onAppear { apply(selected) }
            .onDisappear { stage.play(nil) }
        }
    }

    private var backdropBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Backdrop.allCases) { b in
                    Button {
                        stage.backdrop = b
                    } label: {
                        Circle()
                            .fill(LinearGradient(colors: [Color(uiColor: b.colors.0), Color(uiColor: b.colors.1)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().strokeBorder(stage.backdrop == b ? Color.accentColor : .clear, lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(b.title)
                }
            }
            .padding(8)
            .glassEffect(.regular, in: .capsule)
        }
    }

    private var poseStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(entries) { e in
                    Button { selected = e.id; apply(e.id) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: e.icon).font(.title3)
                            Text(e.name).font(.caption2).lineLimit(1)
                        }
                        .frame(width: 66, height: 58)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(selected == e.id ? .regular.tint(.accentColor.opacity(0.45)).interactive() : .regular.interactive(),
                                 in: .rect(cornerRadius: 16))
                }
            }
            .padding(.horizontal)
        }
    }

    private func apply(_ id: String) {
        guard let e = entries.first(where: { $0.id == id }) else { return }
        stage.play(e.move, loop: e.animated)
        stage.focus(nil)
    }

    private func capture() {
        withAnimation(.easeOut(duration: 0.08)) { flash = true }
        let img = stage.snapshot()
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeIn(duration: 0.25)) { flash = false }
            shot = img
        }
    }
}

private struct Shot: Identifiable {
    let image: UIImage
    var id: ObjectIdentifier { ObjectIdentifier(image) }
}

private struct ShotSheet: View {
    let image: UIImage
    @Binding var message: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 20)).padding(.horizontal)
                HStack(spacing: 12) {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("Moon Wardrobe", image: Image(uiImage: image))) {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.glass)
                    Button("存到相册", systemImage: "photo.on.rectangle") { save() }
                        .buttonStyle(.glassProminent)
                }
                .controlSize(.large)
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(.vertical)
            .navigationTitle("照片")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func save() {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in message = "没有相册权限，请在「设置」里允许添加照片" }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { ok, error in
                Task { @MainActor in message = ok ? "已保存到相册 ✓" : "保存失败：\(error?.localizedDescription ?? "")" }
            }
        }
    }
}
