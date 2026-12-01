import XCTest
import SceneKit
import ZIPFoundation
@testable import MoonWardrobe

@MainActor
final class CatalogTests: XCTestCase {
    func testEveryBuiltInItemBuildsForEveryBody() {
        let items = BuiltInItems.all
        XCTAssertGreaterThanOrEqual(items.count, 55)
        XCTAssertEqual(Set(items.map(\.id)).count, items.count, "单品 ID 重复")
        for slot in Slot.allCases {
            XCTAssertFalse(items.filter { $0.slot == slot }.isEmpty, "槽位 \(slot) 没有单品")
        }
        for preset in BodyPreset.allCases {
            for item in items {
                XCTAssertNotNil(ItemFactory.builders[item.id], "\(item.id) 没有生成器")
                XCTAssertFalse(item.variants.isEmpty, "\(item.id) 没有配色")
                for v in item.variants.indices {
                    let pieces = ItemFactory.pieces(for: item, palette: item.palette(v), metrics: preset.metrics)
                    XCTAssertFalse(pieces.isEmpty, "\(item.id) 在 \(preset) 体型下没有生成任何部件")
                    for p in pieces {
                        var geo = 0
                        p.node.enumerateHierarchy { n, _ in if n.geometry != nil { geo += 1 } }
                        XCTAssertGreaterThan(geo, 0, "\(item.id) 有空部件")
                        let (a, b) = p.node.boundingBox
                        XCTAssertTrue([a.x, a.y, a.z, b.x, b.y, b.z].allSatisfy { $0.isFinite }, "\(item.id) 包围盒异常")
                    }
                }
            }
        }
        print("WARDROBE catalog: \(items.count) items OK")
    }

    func testStarterOutfitIsOwnedAndWearable() {
        let owned = BuiltInItems.starterIDs
        for sel in Outfit.starter.items.values { XCTAssertTrue(owned.contains(sel.itemID), sel.itemID) }
        let avatar = Avatar(preset: .standard, skin: .light)
        avatar.dress(.starter, catalog: .builtIn)
        XCTAssertEqual(Set(Outfit.starter.items.keys).filter { avatar.wearing($0) }.count, Outfit.starter.items.count)
    }

    func testClothesFollowPose() {
        let avatar = Avatar(preset: .standard, skin: .light)
        avatar.wear(Catalog.builtIn.item("hand.wand")!, variant: 0)
        let wand = avatar.rig.handR.childNodes.first { $0.name == "wear:hand" }!
        let before = wand.simdWorldPosition
        avatar.pose([.shoulderR: [-2.8, 0, 0]])
        XCTAssertGreaterThan(simd_distance(before, wand.simdWorldPosition), 0.3, "魔杖应跟着手臂抬起")
    }
}

@MainActor
final class OutfitTests: XCTestCase {
    func testDressConflictsWithTopAndBottom() {
        var o = Outfit.starter
        let cat = Catalog.builtIn
        o.put(cat.item("dress.gown")!)
        XCTAssertNil(o.items[.top])
        XCTAssertNil(o.items[.bottom])
        XCTAssertEqual(o.items[.dress]?.itemID, "dress.gown")
        o.put(cat.item("top.tee")!)
        XCTAssertNil(o.items[.dress])
        XCTAssertEqual(o.items[.hair]?.itemID, "hair.bob", "不相关槽位不受影响")
    }

    func testAvatarRemovesConflictingPieces() {
        let avatar = Avatar(preset: .petite, skin: .tan)
        var o = Outfit.starter
        avatar.dress(o, catalog: .builtIn)
        XCTAssertTrue(avatar.wearing(.top))
        o.put(Catalog.builtIn.item("dress.sun")!)
        avatar.dress(o, catalog: .builtIn)
        XCTAssertFalse(avatar.wearing(.top))
        XCTAssertFalse(avatar.wearing(.bottom))
        XCTAssertTrue(avatar.wearing(.dress))
    }

    func testRandomOutfitOnlyUsesOwnedItems() {
        let owned = BuiltInItems.starterIDs
        for _ in 0..<30 {
            let o = Outfit.random(from: .builtIn, owned: owned)
            for s in o.items.values { XCTAssertTrue(owned.contains(s.itemID)) }
            XCTAssertFalse(o.items[.dress] != nil && (o.items[.top] != nil || o.items[.bottom] != nil))
        }
    }

    func testSaveRoundTripAndShop() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "save-\(UUID().uuidString).json")
        let g = GameState(storeURL: url)
        XCTAssertEqual(g.save.coins, 300)
        let crown = g.catalog.item("hat.crown")!
        XCTAssertTrue(g.buy(crown))
        XCTAssertTrue(g.owns(crown))
        XCTAssertEqual(g.save.coins, 0)
        let wings = g.catalog.item("back.angel")!
        XCTAssertFalse(g.buy(wings), "没钱不能买")
        g.wear(crown, variant: 1)
        g.store(slot: 2)
        XCTAssertEqual(g.record(challenge: "ball", stars: 2), 100)
        XCTAssertEqual(g.record(challenge: "ball", stars: 1), 0, "低于最好成绩不重复发奖")
        XCTAssertEqual(g.record(challenge: "ball", stars: 3), 50)

        let g2 = GameState(storeURL: url)
        XCTAssertEqual(g2.save, g.save)
        XCTAssertEqual(g2.save.outfit.items[.hat], Selection(itemID: "hat.crown", variant: 1))
        XCTAssertEqual(g2.save.coins, 150)
        XCTAssertNotNil(g2.save.saved[2])
    }
}

@MainActor
final class ChallengeTests: XCTestCase {
    func testThemedOutfitBeatsMismatched() {
        let cat = Catalog.builtIn
        let ball = Challenge.all.first { $0.id == "ball" }!
        var good = Outfit()
        good.put(cat.item("hair.bun")!, variant: 0)
        good.put(cat.item("dress.gown")!, variant: 0)
        good.put(cat.item("shoes.heels")!, variant: 0)
        good.put(cat.item("hat.crown")!, variant: 0)
        good.put(cat.item("acc.pearls")!, variant: 0)
        var bad = Outfit()
        bad.put(cat.item("hair.spiky")!, variant: 6)
        bad.put(cat.item("top.hoodie")!, variant: 3)
        bad.put(cat.item("bottom.joggers")!, variant: 0)
        let g = ball.score(good, catalog: cat), b = ball.score(bad, catalog: cat)
        print("WARDROBE score good=\(g.total) bad=\(b.total)")
        XCTAssertGreaterThanOrEqual(g.stars, 2)
        XCTAssertEqual(b.stars, 0)
        XCTAssertGreaterThan(g.total, b.total + 30)
        XCTAssertLessThanOrEqual(g.total, 100)
        XCTAssertEqual(ball.score(Outfit(), catalog: cat).total, 0)
    }

    func testEveryChallengeIsWinnableWithCatalog() {
        // 每个挑战都应能用目录里的单品拿到 3 星（贪心：每个槽位挑得分最高的单品+配色）
        let cat = Catalog.builtIn
        for c in Challenge.all {
            var o = Outfit()
            for slot in Slot.allCases where !(slot == .top || slot == .bottom) || !c.required.contains(.dress) {
                if slot == .dress && !c.required.contains(.dress) && (c.required.contains(.top) || c.required.contains(.bottom)) { continue }
                var best: (Int, ItemDef, Int)?
                for item in cat.items(in: slot) {
                    for v in item.variants.indices {
                        var t = o; t.put(item, variant: v)
                        let s = c.score(t, catalog: cat).total
                        if best == nil || s > best!.0 { best = (s, item, v) }
                    }
                }
                if let best, best.0 >= c.score(o, catalog: cat).total { o.put(best.1, variant: best.2) }
            }
            let s = c.score(o, catalog: cat)
            print("WARDROBE challenge \(c.id) best=\(s.total)")
            XCTAssertEqual(s.stars, 3, "\(c.title) 拿不到 3 星（最高 \(s.total)）")
        }
    }
}

@MainActor
final class ModelTests: XCTestCase {
    private func fixture(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
    }

    func testLoadsTripoStyleAndFox() async throws {
        for name in ["fox.glb", "tripo-style-draco-webp.glb"] {
            let scene = try await ModelLoader.load(fixture(name))
            var geo = 0
            scene.rootNode.enumerateHierarchy { n, _ in if n.geometry != nil { geo += 1 } }
            XCTAssertGreaterThan(geo, 0, name)
        }
    }

    func testImportedHumanoidAvatarFromMixamoFBXZip() async throws {
        let model = try ModelLoader.importFile(fixture("samba-fbx.zip"), into: "TestAvatars")
        let scene = try await ModelLoader.load(model)
        let avatar = try XCTUnwrap(Avatar(imported: scene), "Mixamo 骨骼应能绑定")
        XCTAssertTrue(avatar.isImported)
        let hand = try XCTUnwrap(avatar.binding?.bones["handR"])
        let before = hand.simdWorldPosition
        avatar.pose([.shoulderR: [-2.6, 0, 0], .elbowR: [0, 0, 0]])
        let after = hand.simdWorldPosition
        print("WARDROBE imported hand moved \(simd_distance(before, after)) m; metrics \(avatar.metrics)")
        XCTAssertGreaterThan(simd_distance(before, after), 0.3, "模型的手应跟着 Moon Rig 抬起")
        XCTAssertGreaterThan(after.y, before.y)
        // 衣服按模型尺寸生成
        avatar.dress(.starter, catalog: .builtIn)
        XCTAssertGreaterThan(avatar.wornPieceCount, 4)
        XCTAssertGreaterThan(avatar.metrics.thigh, 0.2)
        XCTAssertLessThan(avatar.metrics.thigh, 0.7)
    }

    func testNonHumanoidIsRejected() async throws {
        let scene = try await ModelLoader.load(fixture("tripo-style-draco-webp.glb"))
        XCTAssertNil(Avatar(imported: scene))
    }

    func testMoonwearRoundTrip() async throws {
        let item = try WearPackage.importModel(fixture("fox.glb"), name: "狐狸挂件", slot: .back)
        XCTAssertEqual(item.imported?.socket, .spine)
        var tuned = item
        tuned.imported!.offset = [0.1, 0.5, -0.25]
        tuned.imported!.scale = 1.7
        tuned.tags = [.cute, .fantasy]
        let pkg = try WearPackage.export(tuned)
        XCTAssertEqual(pkg.pathExtension, "moonwear")
        let back = try WearPackage.importPackage(pkg)
        XCTAssertEqual(back.name, "狐狸挂件")
        XCTAssertEqual(back.slot, .back)
        XCTAssertEqual(back.tags, [.cute, .fantasy])
        XCTAssertEqual(back.imported?.offset, [0.1, 0.5, -0.25])
        XCTAssertEqual(back.imported?.scale, 1.7)

        try await ImportedItems.preload(back.imported!)
        let avatar = Avatar(preset: .standard, skin: .light)
        avatar.wear(back, variant: 0)
        XCTAssertTrue(avatar.wearing(.back))
        var geo = 0
        avatar.rig.node(for: .spine).enumerateHierarchy { n, _ in if n.geometry != nil { geo += 1 } }
        XCTAssertGreaterThan(geo, 2)
    }

    func testMirroredImportedShoes() async throws {
        var item = try WearPackage.importModel(fixture("fox.glb"), name: "鞋", slot: .shoes)
        XCTAssertEqual(item.imported?.mirrored, true)
        try await ImportedItems.preload(item.imported!)
        item.imported!.offset = [0.05, 0, 0]
        let pieces = ImportedItems.pieces(item.imported!)
        XCTAssertEqual(Set(pieces.map(\.socket)), [.footL, .footR])
        XCTAssertEqual(pieces[1].node.simdPosition.x, -0.05, accuracy: 1e-5)
    }

    func testBadPackageGivesReadableError() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "bad-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: dir.appending(path: "readme.txt"))
        let zip = FileManager.default.temporaryDirectory.appending(path: "bad-\(UUID().uuidString).moonwear")
        try FileManager.default.zipItem(at: dir, to: zip, shouldKeepParent: false)
        XCTAssertThrowsError(try WearPackage.importPackage(zip)) { e in
            XCTAssertTrue(e.localizedDescription.contains("manifest"), e.localizedDescription)
        }
    }
}

@MainActor
final class PoseTests: XCTestCase {
    func testPosesShareMoonActionMoves() {
        XCTAssertGreaterThanOrEqual(Poses.stills.count, 8)
        XCTAssertGreaterThanOrEqual(Poses.actionMoves.count, 15, "Moon Action 的待机 / 胜利动作应可用")
        let avatar = Avatar(preset: .standard, skin: .light)
        avatar.dress(.starter, catalog: .builtIn)
        for p in Poses.stills + Poses.actionMoves {
            let ev = MoveEvaluator(p.move, stance: MoonRig.relaxed, juice: false)
            for f in stride(from: 0.0, through: 1.0, by: 0.25) {
                let s = ev.sample(at: ev.totalDuration * f)
                XCTAssertTrue(s.pose.values.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, p.id)
                avatar.pose(s)
            }
        }
    }

    func testThumbnailRenders() async throws {
        let img = await Thumbnails.image(for: Catalog.builtIn.item("hat.witch")!, variant: 0)
        let i = try XCTUnwrap(img)
        XCTAssertGreaterThan(i.size.width, 10)
    }
}
