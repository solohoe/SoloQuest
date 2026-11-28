import Foundation
import XCTest
@testable import SoloQuest

final class PetTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func gear(_ id: String) throws -> Gear { try XCTUnwrap(Gear.catalog.first { $0.id == id }) }

    func testCompanionBondEvolvesAndEvolutionRewardsFollowReversal() throws {
        var profile = Profile()
        let day = QuestDay(now)
        let first = Quest(title: "First", start: day)
        try profile.questBook.save(first, today: day)
        try profile.questBook.setStatus(.complete, for: first.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.game.inventory["sprout"], 1)
        XCTAssertEqual(profile.petProgress().first?.bond, 0)

        try profile.game.equip(gear("sprout"), now: now.addingTimeInterval(10))
        XCTAssertEqual(profile.activeCompanionID, "sprout")
        let tasks = (1...30).map { Quest(title: "Task \($0)", start: day) }
        for task in tasks { try profile.questBook.save(task, today: day) }
        for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: now.addingTimeInterval(20)) }
        profile.reconcileGame(now: now.addingTimeInterval(20))

        var sprout = try XCTUnwrap(profile.petProgress().first { $0.id == "sprout" })
        XCTAssertEqual(sprout.bond, 300)
        XCTAssertEqual(sprout.stage, 2)
        XCTAssertEqual(sprout.stageName, "Leafling")
        XCTAssertEqual(sprout.reached[2], day)
        XCTAssertEqual(sprout.nextThreshold, 1_200)
        XCTAssertEqual(profile.activePetStage, 2)
        let grant = PetGrowth.grantID(pet: "sprout", stage: 2)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == grant && $0.active }.count, 1)
        XCTAssertNotNil(profile.game.unlocked["evolution"])

        try profile.questBook.setStatus(.open, for: tasks[0].id, at: now.addingTimeInterval(25))
        profile.reconcileGame(now: now.addingTimeInterval(25))
        sprout = try XCTUnwrap(profile.petProgress().first { $0.id == "sprout" })
        XCTAssertEqual(sprout.bond, 290)
        XCTAssertEqual(sprout.stage, 1)
        XCTAssertEqual(profile.progression.ledger.first { $0.id == grant }?.active, false)

        try profile.game.equip(gear("sprout"), now: now.addingTimeInterval(30))
        XCTAssertNil(profile.activeCompanionID)
        try profile.questBook.setStatus(.complete, for: tasks[0].id, at: now.addingTimeInterval(40))
        XCTAssertEqual(profile.petProgress().first { $0.id == "sprout" }?.bond, 290)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.companionLog, profile.game.companionLog)
        XCTAssertEqual(restored.game.companionLog?.count, 2)
    }

    func testLegacyCompanionIsBackfilledAndFocusBondIsCappedWithoutManualLogs() throws {
        var profile = Profile()
        profile.game.inventory["fox"] = 1
        profile.game.equipped[.pet] = "fox"
        profile.reconcilePetRewards(now: now)
        profile.reconcilePetRewards(now: now.addingTimeInterval(60))
        XCTAssertEqual(profile.game.companionLog, [CompanionChange(petID: "fox", at: now)])

        try profile.study.log(plan: StudyPlan(), minutes: 120, ended: now.addingTimeInterval(100), now: now.addingTimeInterval(100))
        XCTAssertEqual(profile.petProgress().first { $0.id == "fox" }?.bond, 0)
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now.addingTimeInterval(200))
        profile.study.act(.stop, at: now.addingTimeInterval(200 + 90 * 60))
        let fox = try XCTUnwrap(profile.petProgress().first { $0.id == "fox" })
        XCTAssertEqual(fox.bond, PetGrowth.dailyFocusCap)
        XCTAssertEqual(fox.stage, 1)
        XCTAssertEqual(fox.stageName, "Pocket Kit")
        XCTAssertThrowsError(try profile.game.equip(gear("moth"), now: now))
    }
}
