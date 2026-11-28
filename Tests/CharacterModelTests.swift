import Foundation
import RealityKit
import XCTest
@testable import SoloQuest

final class CharacterModelTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func gear(_ ids: [String]) throws -> [GearSlot: Gear] {
        Dictionary(uniqueKeysWithValues: try ids.map { id in
            let item = try XCTUnwrap(Gear.catalog.first { $0.id == id }, id)
            return (item.slot, item)
        })
    }

    @MainActor
    private func partNames(_ rig: CharacterRig) -> Set<String> {
        var names = Set<String>()
        var stack: [Entity] = [rig.root]
        while let entity = stack.popLast() {
            names.insert(entity.name)
            stack.append(contentsOf: entity.children)
        }
        return names
    }

    @MainActor
    func testEquipmentChangesTheModelAndHelmetsCoverHair() throws {
        let beginner = partNames(CharacterRig.build(appearance: Appearance(), gear: [:]))
        XCTAssertTrue(beginner.isSuperset(of: ["head", "hair", "chest", "thigh", "shin", "foot", "hand"]))
        XCTAssertFalse(beginner.contains("blade"))

        var bearded = Appearance()
        bearded.beard = "Full beard"
        let knight = partNames(CharacterRig.build(appearance: bearded, gear: try gear([
            "steel-helm", "steel-platebody", "steel-platelegs", "steel-sword", "steel-kiteshield"
        ])))
        XCTAssertTrue(knight.isSuperset(of: ["helm", "visor", "pauldron", "ridge", "kneeGuard", "blade", "shield"]))
        XCTAssertFalse(knight.contains("hair"))
        XCTAssertFalse(knight.contains("beard"))

        let mage = partNames(CharacterRig.build(appearance: bearded, gear: try gear([
            "arcanist-hat", "arcanist-robetop", "arcanist-robeskirt", "arcanist-staff"
        ]), petID: "moth", petStage: 3))
        XCTAssertTrue(mage.isSuperset(of: ["cone", "band", "skirt", "hem", "shaft", "orb", "beard", "wing"]))

        let ranger = partNames(CharacterRig.build(appearance: Appearance(), gear: try gear([
            "leather-coif", "leather-bow", "copper-kiteshield"
        ])))
        XCTAssertTrue(ranger.isSuperset(of: ["coif", "coifSide", "upperLimb", "string"]))
        XCTAssertFalse(ranger.contains("shield"), "A bow uses both hands, so the shield is hidden")
    }

    @MainActor
    func testEveryMotionPosesWithoutChangingTheModel() {
        let rig = CharacterRig.build(appearance: Appearance(), gear: [:], petID: "fox", petStage: 2)
        let before = partNames(rig)
        for motion in CharacterMotion.allCases {
            for time: Float in [0, 0.4, 1.3, 2.2] {
                rig.animate(time: time, motion: motion, yaw: 0.5)
            }
        }
        XCTAssertEqual(partNames(rig), before)
        XCTAssertEqual(CharacterMotion(.leveling), .levelUp)
        XCTAssertEqual(CharacterMotion(.sleeping), .rest)
    }

    func testGearLinesAreUniqueAndLevelGated() throws {
        XCTAssertEqual(Set(Gear.catalog.map(\.id)).count, Gear.catalog.count)
        XCTAssertEqual(GearSets.generated.count, 6 * 5 + 3 * 5 + 3 * 4)
        var profile = Profile()
        profile.progression.putGameGrant(id: "seed", title: "Seed", reward: Reward(xp: 0, gold: 100_000), day: QuestDay(now))
        let starmetal = try XCTUnwrap(Gear.catalog.first { $0.id == "starmetal-sword" })
        XCTAssertThrowsError(try profile.buyGear(starmetal, id: UUID(), now: now))
        let copper = try XCTUnwrap(Gear.catalog.first { $0.id == "copper-sword" })
        try profile.buyGear(copper, id: UUID(), now: now)
        XCTAssertEqual(profile.game.inventory["copper-sword"], 1)
        XCTAssertEqual(GearSets.family(of: copper), "Melee")
    }

    func testCollectionMilestonesStayEarnedWhenTheCatalogGrows() {
        var profile = Profile()
        profile.progression.putGameGrant(id: CollectionMilestones.grantID(25), title: "Collection 25%",
                                         reward: CollectionMilestones.rewards[0], day: QuestDay(now))
        profile.reconcileGame(now: now)
        let grant = profile.progression.ledger.first { $0.id == CollectionMilestones.grantID(25) }
        XCTAssertEqual(grant?.active, true)
        XCTAssertEqual(grant?.day, QuestDay(now))
    }

    func testAppearanceWithoutFacialHairDecodesFromOlderProfiles() throws {
        let legacy = Data(#"{"skin":"honey","hair":"brown","hairstyle":"Short","clothes":"green","role":"adventurer"}"#.utf8)
        let appearance = try JSONDecoder().decode(Appearance.self, from: legacy)
        XCTAssertNil(appearance.beard)
    }
}
