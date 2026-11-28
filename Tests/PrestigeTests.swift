import Foundation
import XCTest
@testable import SoloQuest

final class PrestigeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func veteran() -> Profile {
        var profile = Profile()
        profile.progression.putGameGrant(id: "seed", title: "Seed", reward: Reward(xp: 45_000, gold: 0), day: QuestDay(now))
        return profile
    }

    func testPrestigeStartsANewCycleAndKeepsLifetimeProgress() throws {
        var profile = Profile()
        XCTAssertThrowsError(try profile.prestige(id: UUID(), now: now)) { XCTAssertEqual($0 as? PrestigeError, .level) }

        profile = veteran()
        XCTAssertEqual(profile.characterLevel, 30)
        XCTAssertTrue(profile.canPrestige)
        let id = UUID()
        try profile.prestige(id: id, now: now)
        try profile.prestige(id: id, now: now)
        XCTAssertEqual(profile.prestigeRank, 1)
        XCTAssertEqual(profile.prestigeEntries.first?.level, 30)
        XCTAssertEqual(profile.cycleXP, 0)
        XCTAssertEqual(profile.characterLevel, 1)
        XCTAssertEqual(profile.lifetimeLevel, 30)
        XCTAssertEqual(profile.progression.xp, 45_000)
        XCTAssertEqual(profile.game.inventory["laurel-bronze"], 1)
        XCTAssertEqual(PrestigeRules.name(1), "Bronze")
        XCTAssertEqual(PrestigeRules.name(7), "Starlit 3")
        XCTAssertThrowsError(try profile.prestige(id: UUID(), now: now)) { XCTAssertEqual($0 as? PrestigeError, .level) }

        profile.progression.putGameGrant(id: "later", title: "Later", reward: Reward(xp: 1_000, gold: 0), day: QuestDay(now))
        XCTAssertEqual(profile.cycleXP, 1_000)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.prestige, profile.game.prestige)

        XCTAssertThrowsError(try profile.undoPrestige(now: now.addingTimeInterval(86_400))) {
            XCTAssertEqual($0 as? PrestigeError, .undo)
        }
        try profile.undoPrestige(now: now)
        XCTAssertEqual(profile.prestigeRank, 0)
        XCTAssertNil(profile.game.prestige)
        XCTAssertEqual(profile.characterLevel, 30)
        XCTAssertEqual(profile.game.inventory["laurel-bronze"], 1)
    }

    func testDungeonsScaleToTheCycleLevelAndBackupsRejectBrokenHistory() throws {
        var experienced = veteran()
        var prestiged = veteran()
        try prestiged.prestige(id: UUID(), now: now)
        experienced.enterDungeon(.daily, now: now)
        prestiged.enterDungeon(.daily, now: now)
        let before = try XCTUnwrap(experienced.currentDungeon(.daily, now: now)).floorHealth.reduce(0, +)
        let after = try XCTUnwrap(prestiged.currentDungeon(.daily, now: now)).floorHealth.reduce(0, +)
        XCTAssertLessThan(after, before)

        var broken = veteran()
        broken.game.prestige = [PrestigeEntry(id: UUID(), date: now, xp: 40_000, level: 30),
                                PrestigeEntry(id: UUID(), date: now, xp: 10_000, level: 30)]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(broken))) {
            XCTAssertEqual($0 as? BackupError, .invalidData)
        }
    }
}
