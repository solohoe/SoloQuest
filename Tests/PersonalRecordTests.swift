import Foundation
import XCTest
@testable import SoloQuest

final class PersonalRecordTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testTaskRecordsTrackImprovementsFollowReversalAndAcknowledgement() throws {
        var profile = Profile()
        let first = QuestDay(now)
        let next = now.addingTimeInterval(86_400)
        let tasks = ["Read", "Walk", "Write"].map { Quest(title: $0, start: first) }
        for task in tasks { try profile.questBook.save(task, today: first) }
        for task in tasks.prefix(2) { try profile.questBook.setStatus(.complete, for: task.id, at: now) }
        for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: next) }

        var record = try XCTUnwrap(profile.personalRecords().first { $0.kind == .tasksInDay })
        XCTAssertEqual(record.value, 3)
        XCTAssertEqual(record.day, QuestDay(next))
        XCTAssertEqual(record.previous, 2)
        XCTAssertEqual(record.improvements.map(\.value), [2, 3])
        XCTAssertTrue(profile.newPersonalRecords().contains { $0.kind == .tasksInDay })

        profile.acknowledgePersonalRecords()
        XCTAssertTrue(profile.newPersonalRecords().isEmpty)
        XCTAssertEqual(profile.game.recordsSeen?["tasksInDay"], 3)

        try profile.questBook.setStatus(.open, for: tasks[2].id, at: next)
        record = try XCTUnwrap(profile.personalRecords().first { $0.kind == .tasksInDay })
        XCTAssertEqual(record.value, 2)
        XCTAssertEqual(record.day, first)
        XCTAssertTrue(profile.newPersonalRecords().isEmpty)
        XCTAssertEqual(profile.personalRecords(setOn: first).map(\.kind), [.tasksInDay])

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.recordsSeen, profile.game.recordsSeen)
    }

    func testFocusRecordsUseTimedSessionsOnly() throws {
        var profile = Profile()
        try profile.study.log(plan: StudyPlan(), minutes: 300, ended: now, now: now)
        XCTAssertTrue(profile.personalRecords().isEmpty)
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(600))
        try profile.study.start(plan, at: now.addingTimeInterval(1_000))
        profile.study.act(.stop, at: now.addingTimeInterval(2_200))

        let records = Dictionary(uniqueKeysWithValues: profile.personalRecords().map { ($0.kind, $0) })
        XCTAssertEqual(records[.focusInDay]?.value, 30)
        XCTAssertEqual(records[.focusInWeek]?.value, 30)
        XCTAssertEqual(records[.focusInWeek]?.day, Profile.weekStart(QuestDay(now)))
        XCTAssertEqual(records[.longestSession]?.value, 20)
        XCTAssertEqual(PersonalRecordKind.focusInDay.format(90), "1 h 30 min")
        XCTAssertEqual(PersonalRecordKind.longestSession.format(20), "20 min")
    }

    func testFastestDungeonPrefersFewerDaysAndXPFollowsTheLedger() throws {
        var profile = Profile()
        let day = QuestDay(now)
        let task = Quest(title: "Train", start: day)
        try profile.questBook.save(task, today: day)
        profile.enterDungeon(.weekly, now: now)
        try profile.questBook.setStatus(.complete, for: task.id, at: now)
        profile.reconcileGame(now: now)

        let records = Dictionary(uniqueKeysWithValues: profile.personalRecords().map { ($0.kind, $0) })
        let dungeon = try XCTUnwrap(records[.fastestWeeklyDungeon])
        XCTAssertEqual(dungeon.value, 1)
        XCTAssertTrue(dungeon.beats(2))
        XCTAssertFalse(dungeon.beats(1))
        XCTAssertGreaterThan(records[.xpInDay]?.value ?? 0, 0)
        XCTAssertEqual(records[.bestStreak]?.value, 1)

        try profile.questBook.setStatus(.open, for: task.id, at: now)
        profile.reconcileGame(now: now)
        let reversed = profile.personalRecords().map(\.kind)
        XCTAssertFalse(reversed.contains(.fastestWeeklyDungeon))
        XCTAssertFalse(reversed.contains(.tasksInDay))
    }
}
