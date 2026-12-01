import SwiftUI

/// 挑战页：选主题 → 去换装 → 走秀打分。
struct ChallengeView: View {
    @Environment(GameState.self) private var game
    @Environment(Stage.self) private var stage
    @State private var active: Challenge?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(Challenge.all) { c in
                        Button { active = c } label: { row(c) }
                            .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .background(LinearGradient(colors: [Color(uiColor: UIColor(hex: 0xFFE4EC)), Color(uiColor: UIColor(hex: 0xE6E0FA))],
                                       startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .navigationTitle("主题挑战")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { CoinBadge(coins: game.save.coins) } }
            .navigationDestination(item: $active) { c in ChallengeRunView(challenge: c) }
        }
    }

    private func row(_ c: Challenge) -> some View {
        let best = game.save.stars[c.id] ?? 0
        return HStack(spacing: 14) {
            Image(systemName: c.icon)
                .font(.title2)
                .frame(width: 52, height: 52)
                .glassEffect(.regular.tint(Color(uiColor: UIColor(hex: c.colors[0])).opacity(0.6)), in: .circle)
            VStack(alignment: .leading, spacing: 4) {
                Text(c.title).font(.headline)
                Text(c.brief).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                HStack(spacing: 4) {
                    ForEach(c.tags) { t in
                        Text(t.title).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.white.opacity(0.5), in: .capsule)
                    }
                }
            }
            Spacer()
            Stars(count: best)
        }
        .padding(14)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
    }
}

extension Challenge: Hashable {
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct Stars: View {
    let count: Int
    var size: Font = .caption
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star").foregroundStyle(i < count ? .yellow : .secondary)
            }
        }
        .font(size)
    }
}

/// 挑战进行中：舞台 + 换装入口 + 走秀评分。
struct ChallengeRunView: View {
    let challenge: Challenge
    @Environment(GameState.self) private var game
    @Environment(Stage.self) private var stage
    @State private var result: Challenge.Score?
    @State private var reward = 0
    @State private var showDress = false

    var body: some View {
        ZStack(alignment: .bottom) {
            StageView(stage: stage).ignoresSafeArea()
            VStack(spacing: 12) {
                if let result {
                    resultCard(result)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    briefCard
                }
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        Button("去换装", systemImage: "tshirt") { showDress = true }
                            .buttonStyle(.glass)
                        Button("走秀评分", systemImage: "sparkles") { judge() }
                            .buttonStyle(.glassProminent)
                    }
                    .controlSize(.large)
                }
            }
            .padding()
        }
        .navigationTitle(challenge.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDress) {
            DressView()
                .presentationDetents([.large])
        }
        .onChange(of: game.save.outfit) { _, _ in withAnimation { result = nil } }
        .onDisappear { stage.play(nil) }
    }

    private var briefCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(challenge.brief, systemImage: challenge.icon).font(.subheadline)
            HStack(spacing: 6) {
                Text("风格").font(.caption).foregroundStyle(.secondary)
                ForEach(challenge.tags) { Text($0.title).font(.caption.weight(.semibold)) }
                Spacer()
                ForEach(challenge.colors, id: \.self) { c in
                    Circle().fill(Color(uiColor: UIColor(hex: c))).frame(width: 14, height: 14)
                }
            }
            Text("必穿：" + challenge.required.map(\.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private func resultCard(_ s: Challenge.Score) -> some View {
        VStack(spacing: 8) {
            Stars(count: s.stars, size: .title)
            Text("\(s.total) 分").font(.largeTitle.weight(.bold).monospacedDigit())
            Text(s.comment).font(.subheadline)
            HStack(spacing: 16) {
                stat("风格", s.style, 60)
                stat("配色", s.color, 25)
                stat("完整", s.complete, 15)
            }
            if reward > 0 {
                Label("+\(reward) 金币", systemImage: "star.circle.fill").foregroundStyle(.yellow, .primary).font(.headline)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func stat(_ title: String, _ v: Int, _ max: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(v)/\(max)").font(.headline.monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func judge() {
        let s = challenge.score(game.save.outfit, catalog: game.catalog)
        reward = game.record(challenge: challenge.id, stars: s.stars)
        // 走秀：播一个庆祝动作
        let pose = Poses.all.first { $0.id == (s.stars >= 2 ? "victory" : "wave") }
        stage.play(pose?.move, loop: false)
        withAnimation(.spring(duration: 0.5)) { result = s }
    }
}
