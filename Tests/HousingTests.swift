import Foundation
import XCTest
@testable import SoloQuest

final class HousingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func funded(xp: Int = 0, gold: Int) -> Profile {
        var profile = Profile()
        profile.progression.putGameGrant(id: "seed", title: "Seed", reward: Reward(xp: xp, gold: gold), day: QuestDay(now))
        return profile
    }

    func testDecorPurchasesPlacementRulesAndComfort() throws {
        var profile = funded(gold: 1_000)
        let receipt = UUID()
        try profile.buyDecor("bed", receipt: receipt, now: now)
        try profile.buyDecor("bed", receipt: receipt, now: now)
        XCTAssertEqual(profile.game.inventory["decor-bed"], 1)
        XCTAssertEqual(profile.availableGold, 900)

        try profile.placeDecor("bed", column: 0, row: 0)
        XCTAssertEqual(profile.home.occupant(column: 1, row: 0)?.decorID, "bed")
        XCTAssertThrowsError(try profile.placeDecor("bed", column: 0, row: 1)) {
            XCTAssertEqual($0 as? HomeError, .unavailable)
        }
        try profile.buyDecor("fern", receipt: UUID(), now: now)
        XCTAssertThrowsError(try profile.placeDecor("fern", column: 1, row: 0)) { XCTAssertEqual($0 as? HomeError, .space) }
        XCTAssertThrowsError(try profile.placeDecor("fern", column: 0, row: 3)) { XCTAssertEqual($0 as? HomeError, .space) }
        try profile.placeDecor("fern", column: 2, row: 0)
        XCTAssertEqual(profile.home.comfort, 8)

        try profile.buyDecor("bed", receipt: UUID(), now: now)
        XCTAssertThrowsError(try profile.placeDecor("bed", column: 2, row: 1)) { XCTAssertEqual($0 as? HomeError, .space) }
        XCTAssertThrowsError(try profile.buyDecor("desk", receipt: UUID(), now: now)) { XCTAssertEqual($0 as? HomeError, .locked) }
        XCTAssertThrowsError(try profile.buyDecor("fireplace", receipt: UUID(), now: now)) { XCTAssertEqual($0 as? HomeError, .locked) }
        XCTAssertThrowsError(try profile.upgradeHome(receipt: UUID(), now: now)) { XCTAssertEqual($0 as? HomeError, .level) }

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.home, profile.game.home)

        let bed = try XCTUnwrap(profile.home.placements.first { $0.decorID == "bed" })
        profile.removePlacement(bed.id)
        XCTAssertEqual(profile.unplacedDecor(try XCTUnwrap(HomeDecor.find("bed"))), 2)

        var invalid = profile
        invalid.game.home?.placements.append(HomePlacement(decorID: "fern", column: 0, row: 2))
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(invalid))) {
            XCTAssertEqual($0 as? BackupError, .invalidData)
        }
    }

    func testUpgradesNeedLevelAndGoldAndEarnedDecorStaysOwned() throws {
        var profile = funded(xp: 600, gold: 600)
        try profile.buyDecor("bed", receipt: UUID(), now: now)
        let receipt = UUID()
        try profile.upgradeHome(receipt: receipt, now: now)
        try profile.upgradeHome(receipt: receipt, now: now)
        XCTAssertEqual(profile.home.tier, 2)
        XCTAssertEqual(profile.home.layout.columns, 4)
        XCTAssertEqual(profile.availableGold, 0)
        try profile.placeDecor("bed", column: 2, row: 1)
        XCTAssertThrowsError(try profile.upgradeHome(receipt: UUID(), now: now)) { XCTAssertEqual($0 as? HomeError, .level) }

        XCTAssertNil(profile.game.inventory["decor-desk"])
        profile.game.unlocked["scholar"] = AchievementUnlock(date: now, reward: Reward(xp: 0, gold: 0))
        profile.reconcileHomeUnlocks()
        XCTAssertEqual(profile.game.inventory["decor-desk"], 1)
        profile.game.unlocked["scholar"] = nil
        profile.reconcileHomeUnlocks()
        XCTAssertEqual(profile.game.inventory["decor-desk"], 1)
    }

    func testManorAndNewFurnitureFollowLevelAndGold() throws {
        var profile = funded(xp: 0, gold: 20_000)
        XCTAssertThrowsError(try profile.buyDecor("piano", receipt: UUID(), now: now)) { XCTAssertEqual($0 as? HomeError, .locked) }
        try profile.buyDecor("sofa", receipt: UUID(), now: now)
        try profile.placeDecor("sofa", column: 1, row: 1)
        profile.progression.putGameGrant(id: "levels", title: "Levels", reward: Reward(xp: 2_000_000, gold: 0), day: QuestDay(now))
        XCTAssertGreaterThanOrEqual(profile.lifetimeLevel, 40)
        try profile.buyDecor("piano", receipt: UUID(), now: now)
        for _ in 2...5 { try profile.upgradeHome(receipt: UUID(), now: now) }
        XCTAssertEqual(profile.home.layout.name, "Hilltop Manor")
        XCTAssertEqual(profile.home.layout.columns, 6)
        try profile.placeDecor("piano", column: 4, row: 3)
        XCTAssertEqual(profile.home.comfort, 40 + 6 + 8)
        XCTAssertNoThrow(try profile.upgradeHome(receipt: UUID(), now: now), "Nothing past the manor")
        XCTAssertEqual(profile.home.tier, 5)
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.home, profile.game.home)
    }
}
