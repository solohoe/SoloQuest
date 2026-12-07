import Foundation
import RealityKit
import XCTest
@testable import SoloQuest

final class CreatureModelTests: XCTestCase {
    @MainActor
    private func names(_ root: Entity) -> [String] {
        var names: [String] = []
        var stack: [Entity] = [root]
        while let entity = stack.popLast() {
            names.append(entity.name)
            stack.append(contentsOf: entity.children)
        }
        return names
    }

    @MainActor
    private func meshCount(_ root: Entity) -> Int {
        var count = 0
        var stack: [Entity] = [root]
        while let entity = stack.popLast() {
            if (entity as? ModelEntity)?.model != nil { count += 1 }
            stack.append(contentsOf: entity.children)
        }
        return count
    }

    @MainActor
    func testFacesHandsAndFeetHaveDetail() throws {
        let plain = Set(names(CharacterRig.build(appearance: Appearance(), gear: [:]).root))
        XCTAssertTrue(plain.isSuperset(of: ["eyeWhite", "eye", "glint", "brows", "mouth", "mouthCorner", "chin", "ear",
                                            "hand", "fingers", "thumb", "sole", "foot", "toe"]))

        var bald = Appearance()
        bald.hairstyle = "Bald"
        XCTAssertTrue(Set(names(CharacterRig.build(appearance: bald, gear: [:]).root)).contains("brows"),
                      "Bald characters keep their brows")

        let gloves = try XCTUnwrap(Gear.catalog.first { $0.slot == .gloves })
        let boots = try XCTUnwrap(Gear.catalog.first { $0.slot == .boots })
        let geared = Set(names(CharacterRig.build(appearance: Appearance(), gear: [.gloves: gloves, .boots: boots]).root))
        XCTAssertTrue(geared.isSuperset(of: ["glove", "fingers", "thumb", "bootShaft", "bootCuff"]))
        XCTAssertFalse(geared.contains("hand"), "Gloves replace bare hands")

        let helm = try XCTUnwrap(Gear.catalog.first { $0.id == "steel-helm" })
        XCTAssertFalse(names(CharacterRig.build(appearance: Appearance(), gear: [.helmet: helm]).root).contains("ear"),
                       "A full helm covers the ears")
    }

    @MainActor
    func testEveryPetStageHasItsOwnModel() {
        for species in PetSpecies.all.map(\.id) {
            var seen: [[String]] = []
            for stage in 1...4 {
                let rig = PetRig.build(species, stage: stage)
                let parts = names(rig.root).sorted()
                XCTAssertTrue(parts.contains("petBody"), "\(species) \(stage)")
                XCTAssertTrue(parts.contains("petEye"), "\(species) \(stage)")
                XCTAssertFalse(seen.contains(parts), "\(species) stage \(stage) should differ from earlier stages")
                seen.append(parts)
                XCTAssertGreaterThan(meshCount(rig.root), 8)
            }
        }
        let fox = Set(names(PetRig.build("fox", stage: 3).root))
        XCTAssertTrue(fox.isSuperset(of: ["tailTip", "emberFleck", "bandana", "snout"]))
        XCTAssertTrue(Set(names(PetRig.build("fox", stage: 4).root)).isSuperset(of: ["auroraStripe", "sparkle"]))
        XCTAssertTrue(Set(names(PetRig.build("moth", stage: 1).root)).contains("segment"), "Glow Grub is a grub")
        XCTAssertFalse(Set(names(PetRig.build("moth", stage: 1).root)).contains("wing"))
        XCTAssertTrue(Set(names(PetRig.build("moth", stage: 2).root)).isSuperset(of: ["wing", "abdomen", "antennaTip"]))
        XCTAssertTrue(Set(names(PetRig.build("sprout", stage: 3).root)).contains("petal"))
        XCTAssertTrue(Set(names(PetRig.build("sprout", stage: 4).root)).isSuperset(of: ["canopy", "mossCollar", "leafArm"]))
        XCTAssertEqual(PetRig.build("unknown", stage: 9).species, "sprout")
        XCTAssertEqual(PetRig.build("unknown", stage: 9).stage, 4)
    }

    @MainActor
    func testBossesShowDefeat() {
        for look in BossLook.allCases {
            let standing = BossRig.build(look, defeated: false)
            let beaten = BossRig.build(look, defeated: true)
            XCTAssertTrue(names(standing.root).contains("bossEye"), look.rawValue)
            XCTAssertFalse(names(standing.root).contains("coin"))
            XCTAssertTrue(Set(names(beaten.root)).isSuperset(of: ["coin", "chestLid", "sparkle"]), look.rawValue)
            XCTAssertGreaterThan(meshCount(standing.root), 10)
        }
        XCTAssertTrue(names(BossRig.build(.guardian, defeated: false).root).contains("bossBlade"))
        XCTAssertTrue(names(BossRig.build(.wisp, defeated: false).root).contains("wispShard"))
        XCTAssertTrue(names(BossRig.build(.golem, defeated: false).root).contains("moss"))
    }

    @MainActor
    func testAnimationKeepsModelsIntactAndBounded() {
        let pets = PetSpecies.all.flatMap { species in (1...4).map { PetRig.build(species.id, stage: $0) } }
        for pet in pets {
            let before = names(pet.root)
            for time: Float in [0, 0.3, 1.1, 2.7, 6.2] {
                pet.animate(time: time, resting: false)
                pet.animate(time: time, resting: true)
            }
            XCTAssertEqual(names(pet.root), before)
            let bounds = pet.root.visualBounds(relativeTo: nil)
            XCTAssertLessThan(bounds.extents.y, 1.2, "\(pet.species) \(pet.stage) stays pet-sized")
            XCTAssertGreaterThanOrEqual(bounds.min.y, -0.01, "\(pet.species) \(pet.stage) stays above the ground")
        }
        for look in BossLook.allCases {
            for defeated in [false, true] {
                let boss = BossRig.build(look, defeated: defeated)
                for time: Float in [0, 0.8, 3.3] { boss.animate(time: time) }
                let bounds = boss.root.visualBounds(relativeTo: nil)
                XCTAssertGreaterThan(bounds.extents.y, 0.8, look.rawValue)
                XCTAssertLessThan(bounds.extents.y, 3.2, look.rawValue)
            }
        }
        let rig = CharacterRig.build(appearance: Appearance(), gear: [:], petID: "moth", petStage: 4)
        let before = names(rig.root)
        for motion in CharacterMotion.allCases {
            for time: Float in [0, 3.8, 1.2] { rig.animate(time: time, motion: motion, yaw: 0) }
        }
        XCTAssertEqual(names(rig.root), before)
    }
}
