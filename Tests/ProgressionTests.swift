import Foundation
import XCTest
@testable import SoloQuest

final class ProgressionTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 1, day: day, hour: 12))!
    }

    func testQuestRewardSnapshotSurvivesEditAndReversal() throws {
        let now = date(1)
        let day = QuestDay(now, calendar: calendar)
        let skillA = UUID()
        let skillB = UUID()
        var quest = Quest()
        quest.title = "Practice"
        quest.start = day
        quest.difficulty = .hard
        quest.skillWeights = [skillA: 70, skillB: 30]
        var book = QuestBook()
        var progression = Progression()
        try book.save(quest, today: day)
        try book.setStatus(.complete, for: quest.id, at: now, calendar: calendar)
        progression.reconcile(book, now: now, calendar: calendar)
        XCTAssertEqual(progression.xp, 200)
        XCTAssertEqual(progression.gold, 70)
        XCTAssertEqual(progression.xp(for: skillA), 70)
        XCTAssertEqual(progression.xp(for: skillB), 30)
        let originalIDs = progression.ledger.map(\.id)

        try book.setStatus(.open, for: quest.id, at: now, calendar: calendar)
        progression.reconcile(book, now: now, calendar: calendar)
        XCTAssertEqual(progression.gold, 0)
        XCTAssertEqual(progression.xp(for: skillA), 0)
        XCTAssertEqual(progression.ledger.map(\.id), originalIDs)

        quest.customXP = 1
        quest.skillWeights = [skillA: 100]
        try book.save(quest, today: day)
        try book.setStatus(.complete, for: quest.id, at: now, calendar: calendar)
        progression.reconcile(book, now: now, calendar: calendar)
        progression.reconcile(book, now: now, calendar: calendar)
        XCTAssertEqual(progression.xp, 200)
        XCTAssertEqual(progression.xp(for: skillA), 70)
        XCTAssertEqual(progression.ledger.map(\.id), originalIDs)
    }

    func testStreakBonusesAndHealthAfterMissedDays() throws {
        let first = QuestDay(date(1), calendar: calendar)
        var quest = Quest()
        quest.start = first
        quest.title = "Read"
        var book = QuestBook()
        try book.save(quest, today: first)
        for day in 1...7 { try book.setStatus(.complete, for: quest.id, at: date(day), calendar: calendar) }
        var progression = Progression()
        progression.healthStart = first
        progression.reconcile(book, now: date(7), calendar: calendar)
        XCTAssertEqual(progression.currentStreak, 7)
        XCTAssertEqual(progression.bestStreak, 7)
        XCTAssertEqual(progression.ledger.filter { $0.id.hasPrefix("seven-") && $0.active }.count, 1)

        progression.reconcile(book, now: date(10), calendar: calendar)
        XCTAssertEqual(progression.currentStreak, 0)
        XCTAssertEqual(progression.health, 80)
        let settled = progression.healthLog
        progression.reconcile(book, now: date(10), calendar: calendar)
        XCTAssertEqual(progression.healthLog, settled)
    }

    func testRestAndRecoveryKeepXP() throws {
        let first = QuestDay(date(1), calendar: calendar)
        var quest = Quest()
        quest.start = first
        quest.title = "Walk"
        quest.healthReward = 15
        var book = QuestBook()
        try book.save(quest, today: first)
        var state = Progression()
        state.healthStart = first
        state.restThrough = QuestDay(date(2), calendar: calendar)
        state.reconcile(book, now: date(13), calendar: calendar)
        XCTAssertEqual(state.health, 0)
        try book.setStatus(.complete, for: quest.id, at: date(13), calendar: calendar)
        state.reconcile(book, now: date(13), calendar: calendar)
        XCTAssertEqual(state.health, 15)
        XCTAssertEqual(state.xp, 150)
    }

    func testCurveAndRounding() {
        let first = UUID()
        let second = UUID()
        let split = RewardGrant.split(51, weights: [first: 70, second: 30])
        XCTAssertEqual(split[first], 36)
        XCTAssertEqual(split[second], 15)
        XCTAssertEqual(LevelCurve.level(for: 0), 1)
        XCTAssertEqual(LevelCurve.level(for: LevelCurve.threshold(25) - 1), 24)
        XCTAssertEqual(LevelCurve.threshold(99), 1_041_074)
        XCTAssertEqual(LevelCurve.level(for: Int.max), 99)
    }
}
