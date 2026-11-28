import Foundation
import XCTest
@testable import SoloQuest

final class AdventureWorldTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date { now.addingTimeInterval(Double(offset) * 86_400) }

    func testTravelStartsAtTheJourneyAndArrivalRewardsFollowReversal() throws {
        var profile = Profile()
        let start = QuestDay(now)
        var early = Quest(title: "Before the journey", start: start)
        early.recurrence = .once
        try profile.questBook.save(early, today: start)
        try profile.questBook.setStatus(.complete, for: early.id, at: now.addingTimeInterval(-100))
        XCTAssertNil(profile.worldProgress().current)

        profile.beginJourney(now: now)
        profile.beginJourney(now: day(1))
        XCTAssertEqual(profile.game.world?.started, now)
        XCTAssertEqual(profile.worldProgress().current?.region.id, "meadow")
        XCTAssertEqual(profile.worldProgress().distance, 0)

        let tasks = (1...5).map { Quest(title: "Task \($0)", start: start) }
        for task in tasks { try profile.questBook.save(task, today: start) }
        for offset in 0..<3 {
            for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: day(offset)) }
        }
        profile.reconcileGame(now: day(2))
        var world = profile.worldProgress()
        XCTAssertGreaterThanOrEqual(world.distance, 150)
        XCTAssertEqual(world.current?.region.id, "market")
        XCTAssertEqual(world.current?.reachedOn, QuestDay(day(2)))
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == "region-market" && $0.active }.count, 1)
        XCTAssertEqual(profile.game.inventory["river-lantern"], 1)

        for task in tasks { try profile.questBook.setStatus(.open, for: task.id, at: day(2)) }
        profile.reconcileGame(now: day(2))
        world = profile.worldProgress()
        XCTAssertLessThan(world.distance, 150)
        XCTAssertEqual(world.current?.region.id, "meadow")
        XCTAssertEqual(profile.progression.ledger.first { $0.id == "region-market" }?.active, false)
        XCTAssertEqual(profile.game.inventory["river-lantern"], 1)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.world, profile.game.world)
    }

    func testGatedRegionsWaitForTheirRequirementAndManualLogsDoNotTravel() throws {
        var profile = Profile()
        let start = QuestDay(now)
        profile.beginJourney(now: now)
        try profile.study.log(plan: StudyPlan(), minutes: 600, ended: now, now: now)
        XCTAssertEqual(profile.worldProgress().distance, 0)

        let tasks = (1...20).map { Quest(title: "Task \($0)", start: start) }
        for task in tasks { try profile.questBook.save(task, today: start) }
        for offset in 0..<3 {
            for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: day(offset)) }
        }
        profile.enterDungeon(.daily, now: day(3))
        for task in tasks.prefix(19) { try profile.questBook.setStatus(.complete, for: task.id, at: day(3)) }

        var world = profile.worldProgress()
        XCTAssertEqual(world.distance, 790)
        XCTAssertEqual(world.current?.region.id, "forest")
        XCTAssertEqual(world.next?.region.id, "cliffs")
        XCTAssertFalse(world.next?.distanceMet ?? true)

        try profile.questBook.setStatus(.complete, for: tasks[19].id, at: day(3))
        world = profile.worldProgress()
        let cliffs = try XCTUnwrap(world.regions.first { $0.id == "cliffs" })
        XCTAssertEqual(world.distance, 800)
        XCTAssertTrue(cliffs.distanceMet && cliffs.gateMet)
        XCTAssertEqual(cliffs.reachedOn, QuestDay(day(3)))
        XCTAssertEqual(world.next?.region.id, "pass")
        XCTAssertFalse(world.next?.gateMet ?? true)
    }

    func testGateBlocksArrivalWhenDistanceIsMet() throws {
        var profile = Profile()
        let start = QuestDay(now)
        profile.beginJourney(now: now)
        let tasks = (1...20).map { Quest(title: "Task \($0)", start: start) }
        for task in tasks { try profile.questBook.save(task, today: start) }
        for offset in 0..<4 {
            for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: day(offset)) }
        }
        let world = profile.worldProgress()
        XCTAssertEqual(world.distance, 800)
        XCTAssertEqual(world.current?.region.id, "forest")
        XCTAssertEqual(world.next?.region.id, "cliffs")
        XCTAssertTrue(world.next?.distanceMet ?? false)
        XCTAssertFalse(world.next?.gateMet ?? true)
        XCTAssertNil(world.regions.first { $0.id == "pass" }?.reachedOn)
    }
}
