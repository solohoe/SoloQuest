import Foundation
import XCTest
@testable import SoloQuest

final class TaskDeletionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func date(_ offset: Int) -> Date { now.addingTimeInterval(Double(offset) * 86_400) }

    func testDeletingATaskKeepsEarnedRewardsAndPastPerfectDays() throws {
        var profile = Profile()
        profile.progression.addStarterSkills()
        let skill = try XCTUnwrap(profile.progression.skills.first)
        let start = QuestDay(date(-2))
        var read = Quest(title: "Read", start: start)
        read.recurrence = .everyDay
        read.skillWeights = [skill.id: 100]
        var walk = Quest(title: "Walk", start: start)
        walk.recurrence = .everyDay
        try profile.questBook.save(read, today: start)
        try profile.questBook.save(walk, today: start)
        for task in [read, walk] { try profile.questBook.setStatus(.complete, for: task.id, at: date(-1)) }
        profile.reconcileGame(now: now)
        let xp = profile.progression.xp
        let skillXP = profile.progression.xp(for: skill.id)
        XCTAssertGreaterThan(skillXP, 0)
        let perfect = profile.progression.ledger.filter { $0.id.hasPrefix("perfect-") && $0.active }.count
        XCTAssertEqual(perfect, 1)

        try profile.deleteTask(read.id, now: now)
        profile.reconcileGame(now: now)
        XCTAssertFalse(profile.questBook.quests.contains { $0.id == read.id })
        XCTAssertEqual(profile.questBook.deletedTasks?.map(\.id), [read.id])
        XCTAssertFalse(profile.questBook.deletedTasks?.first?.isScheduled(on: QuestDay(now)) ?? true, "Stops repeating")
        XCTAssertEqual(profile.progression.xp, xp, "Earned XP is kept")
        XCTAssertEqual(profile.progression.xp(for: skill.id), skillXP, "Skill XP is kept")
        XCTAssertEqual(profile.progression.ledger.filter { $0.id.hasPrefix("perfect-") && $0.active }.count, perfect)

        // Today only Walk is due, so finishing it alone is a perfect day.
        try profile.questBook.setStatus(.complete, for: walk.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id.hasPrefix("perfect-") && $0.active }.count, 2)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.questBook.deletedTasks, profile.questBook.deletedTasks)
        XCTAssertThrowsError(try profile.deleteTask(read.id, now: now), "Already deleted")
    }

    func testDeletingATaskClearsLinksAndRespectsActiveBattles() throws {
        var profile = Profile()
        let today = QuestDay(now)
        var goal = Quest(title: "Run 50 km", start: today)
        goal.period = .monthly
        goal.measure = .number
        goal.target = 50
        goal.deadline = QuestDay(date(20))
        try profile.questBook.save(goal, today: today)
        var run = Quest(title: "Run", start: today)
        run.parentID = goal.id
        run.measure = .checklist
        try profile.questBook.save(run, today: today)
        let stretch = Quest(title: "Stretch", start: today)
        try profile.questBook.save(stretch, today: today)
        profile.questBook.quests[2].prerequisiteIDs = [run.id]
        profile.questBook.calendarBlocks = [TimeBlock(title: "Run", day: today, startMinute: 420, minutes: 30, taskID: run.id)]

        try profile.deleteTask(run.id, now: now)
        XCTAssertNil(profile.questBook.quests.first { $0.id == stretch.id }?.prerequisiteIDs)
        XCTAssertNil(profile.questBook.calendarBlocks?.first?.taskID)
        XCTAssertEqual(profile.questBook.calendarBlocks?.first?.title, "Run", "The time block itself stays")

        var boss = Boss(name: "Marathon Wyrm")
        boss.goal = goal.id
        boss.started = now
        boss.deadline = QuestDay(date(10))
        profile.game.bosses = [boss]
        XCTAssertThrowsError(try profile.deleteTask(goal.id, now: now)) { error in
            XCTAssertEqual(error as? TaskDeletionError, .bossGoal("Marathon Wyrm"))
        }
        XCTAssertNoThrow(try profile.deleteTask(goal.id, now: date(11)), "A battle past its deadline no longer blocks")
        XCTAssertNoThrow(try ProfileBackup.decode(ProfileBackup.encode(profile)))
    }
}
