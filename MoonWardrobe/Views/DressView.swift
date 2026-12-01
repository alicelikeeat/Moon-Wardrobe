import SwiftUI

/// 换装页：上方舞台，下方槽位 + 单品网格（Liquid Glass）。
struct DressView: View {
    @Environment(GameState.self) private var game
    @Environment(Stage.self) private var stage
    @State private var slot: Slot = .hair
    @State private var pendingBuy: ItemDef?
    @State private var toast: String?
    @Namespace private var glass

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                StageView(stage: stage)
                    .ignoresSafeArea()
                VStack(spacing: 10) {
                    slotBar
                    itemGrid
                }
                .padding(.bottom, 8)
            }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .padding(.top, 8)
                }
            }
            .navigationTitle("换装")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CoinBadge(coins: game.save.coins)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("随机", systemImage: "dice") { game.randomize(); redress() }
                    Menu("搭配", systemImage: "square.stack.3d.up") {
                        Section("保存当前搭配") {
                            ForEach(0..<3, id: \.self) { i in
                                Button("存到 \(i + 1) 号", systemImage: "square.and.arrow.down") { game.store(slot: i); flash("已保存到 \(i + 1) 号") }
                            }
                        }
                        Section("读取") {
                            ForEach(0..<3, id: \.self) { i in
                                Button("\(i + 1) 号搭配", systemImage: "tshirt") { game.restore(slot: i); redress() }
                                    .disabled(game.save.saved[i] == nil)
                            }
                        }
                        Button("全部脱下", systemImage: "xmark.circle", role: .destructive) { game.clear(); redress() }
                    }
                }
            }
            .alert(item: $pendingBuy) { item in
                if game.save.coins >= item.price {
                    Alert(title: Text("购买「\(item.name)」"), message: Text("花费 \(item.price) 金币"),
                          primaryButton: .default(Text("购买")) {
                              if game.buy(item) { game.wear(item, variant: 0); redress(); flash("获得 \(item.name)！") }
                          }, secondaryButton: .cancel())
                } else {
                    Alert(title: Text("金币不够"), message: Text("还差 \(item.price - game.save.coins) 金币。去「挑战」赢金币吧！"),
                          dismissButton: .default(Text("好")))
                }
            }
            .onChange(of: slot) { _, s in stage.focus(s) }
        }
    }

    private var slotBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Slot.allCases) { s in
                        Button {
                            withAnimation(.snappy) { slot = s }
                        } label: {
                            Label(s.title, systemImage: s.icon)
                                .font(.subheadline.weight(slot == s ? .bold : .regular))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(slot == s ? .regular.tint(.accentColor.opacity(0.45)).interactive() : .regular.interactive(), in: .capsule)
                        .glassEffectID(s.id, in: glass)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private var itemGrid: some View {
        let items = game.catalog.items(in: slot)
        let current = game.save.outfit.items[slot]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(slot.title).font(.headline)
                Spacer()
                if current != nil {
                    Button("脱下", systemImage: "minus.circle") { game.takeOff(slot); redress() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(items) { item in
                        ItemCard(item: item, owned: game.owns(item), selected: current?.itemID == item.id,
                                 variant: current?.itemID == item.id ? current!.variant : 0) { variant in
                            tap(item, variant: variant)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 150)
            if let current, let item = game.catalog.item(current.itemID), item.variants.count > 1 {
                HStack(spacing: 10) {
                    Text("配色").font(.caption).foregroundStyle(.secondary)
                    ForEach(item.variants.indices, id: \.self) { i in
                        Button {
                            game.wear(item, variant: i); redress()
                        } label: {
                            SwatchDot(palette: item.variants[i], selected: i == current.variant)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("配色 \(i + 1)")
                    }
                }
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 12)
    }

    private func tap(_ item: ItemDef, variant: Int) {
        guard game.owns(item) else { pendingBuy = item; return }
        if game.save.outfit.items[item.slot]?.itemID == item.id {
            game.takeOff(item.slot)
        } else {
            game.wear(item, variant: variant)
        }
        redress()
    }

    private func redress() {
        Task { await stage.dress(game.save.outfit, catalog: game.catalog) }
    }

    private func flash(_ s: String) {
        withAnimation { toast = s }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { toast = nil }
        }
    }
}

struct CoinBadge: View {
    let coins: Int
    var body: some View {
        Label("\(coins)", systemImage: "star.circle.fill")
            .font(.subheadline.monospacedDigit().weight(.semibold))
            .foregroundStyle(.yellow, .primary)
            .contentTransition(.numericText())
            .animation(.snappy, value: coins)
    }
}

struct SwatchDot: View {
    let palette: ItemPalette
    var selected = false
    var body: some View {
        ZStack {
            Circle().fill(Color(uiColor: palette.mainColor))
            Circle().trim(from: 0.5, to: 1).fill(Color(uiColor: palette.accentColor)).rotationEffect(.degrees(45))
                .opacity(palette.accent == palette.main ? 0 : 1)
        }
        .frame(width: 26, height: 26)
        .overlay(Circle().strokeBorder(selected ? Color.accentColor : .white.opacity(0.6), lineWidth: selected ? 3 : 1))
    }
}

/// 单品卡片：预览图标 + 名称 + 价格 / 锁。
struct ItemCard: View {
    let item: ItemDef
    let owned: Bool
    let selected: Bool
    let variant: Int
    let action: (Int) -> Void

    var body: some View {
        Button { action(variant) } label: {
            VStack(spacing: 6) {
                ItemThumbnail(item: item, variant: variant)
                    .frame(width: 84, height: 84)
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Color.accentColor).padding(4)
                        } else if !owned {
                            Image(systemName: "lock.fill").font(.caption).padding(6)
                        }
                    }
                Text(item.name).font(.caption).lineLimit(1)
                if owned {
                    Text(item.imported != nil ? "导入" : "已拥有").font(.caption2).foregroundStyle(.secondary)
                } else {
                    Label("\(item.price)", systemImage: "star.circle.fill").font(.caption2.monospacedDigit()).foregroundStyle(.yellow, .secondary)
                }
            }
            .frame(width: 96)
            .padding(.vertical, 6)
            .background(selected ? Color.accentColor.opacity(0.18) : .clear, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name)\(owned ? "" : "，\(item.price) 金币")")
    }
}

/// 单品缩略图（离屏渲染一次后缓存）。
struct ItemThumbnail: View {
    let item: ItemDef
    let variant: Int
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.35))
            if let image {
                Image(uiImage: image).resizable().scaledToFit().padding(4)
            } else {
                Image(systemName: item.slot.icon).font(.title2).foregroundStyle(Color(uiColor: item.palette(variant).mainColor))
            }
        }
        .task(id: "\(item.id)#\(variant)") {
            image = await Thumbnails.image(for: item, variant: variant)
        }
    }
}
