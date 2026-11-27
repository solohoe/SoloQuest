import Foundation
import XCTest
@testable import SoloQuest

final class DungeonTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDungeonRosterAndVictoryGrantsAreStableAcrossReversal() throws {
        var profile = Profile()
        let day = QuestDay(now)
        let task = Quest(title: "Read", start: day)
        try profile.questBook.save(task, today: day)
        profile.enterDungeon(.daily, now: now)
        profile.enterDungeon(.daily, now: now)
        let run = try XCTUnwrap(profile.currentDungeon(.daily, now: now))
        let later = Quest(title: "Extra task", start: day)
        try profile.questBook.save(later, today: day)
        try profile.questBook.setStatus(.complete, for: later.id, at: now)
        XCTAssertEqual(profile.dungeonProgress(run).damage, 0)
        try profile.questBook.setStatus(.complete, for: task.id, at: now)
        profile.reconcileGame(now: now)
        profile.reconcileGame(now: now)
        XCTAssertTrue(profile.dungeonProgress(run).won)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == run.id && $0.active }.count, 1)
        try profile.questBook.setStatus(.open, for: task.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertFalse(profile.dungeonProgress(run).won)
        XCTAssertEqual(profile.progression.ledger.first { $0.id == run.id }?.active, false)
        XCTAssertEqual(profile.game.inventory["dungeon-charm"], 1)
        let backup = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(backup.game.dungeonRuns, profile.game.dungeonRuns)
    }

    func testDungeonFocusCapsAndIgnoresManualStudyLogs() throws {
        var profile = Profile()
        profile.game.dungeonSettings = DungeonSettings(focusDamagePerMinute: 3, dailyFocusCap: 5)
        profile.enterDungeon(.weekly, now: now)
        let run = try XCTUnwrap(profile.currentDungeon(.weekly, now: now))
        try profile.study.log(plan: StudyPlan(), minutes: 120, ended: now, now: now)
        XCTAssertEqual(profile.dungeonProgress(run).damage, 0)
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(600))
        XCTAssertEqual(profile.dungeonProgress(run).damage, 15)
    }
}
