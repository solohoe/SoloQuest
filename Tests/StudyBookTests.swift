import Foundation
import XCTest
@testable import SoloQuest

final class StudyBookTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func time(_ seconds: TimeInterval) -> Date {
        base.addingTimeInterval(seconds)
    }

    func testCountdownCapsAtPersistedDeadlineAndSavesOnce() throws {
        var study = StudyBook()
        var plan = StudyPlan()
        plan.minutes = 2
        try study.start(plan, at: base)
        XCTAssertEqual(study.active?.deadline, time(120))
        let data = try JSONEncoder().encode(study)
        study = try JSONDecoder().decode(StudyBook.self, from: data)
        study.settle(at: time(500))
        study.settle(at: time(600))
        XCTAssertNil(study.active)
        XCTAssertEqual(study.sessions.count, 1)
        XCTAssertEqual(study.sessions.first?.ended, time(120))
        XCTAssertEqual(study.sessions.first?.seconds, 120)
        XCTAssertEqual(study.sessions.first?.reward, Reward(xp: 4, gold: 1))
    }

    func testStopwatchExcludesPauseAndCancel() throws {
        var study = StudyBook()
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try study.start(plan, at: base)
        XCTAssertNil(study.active?.deadline)
        study.act(.pause, at: time(60))
        XCTAssertEqual(study.active?.elapsed(at: time(600)), 60)
        study.act(.resume, at: time(600))
        study.act(.stop, at: time(670))
        XCTAssertEqual(study.sessions.first?.seconds, 130)
        try study.start(plan, at: time(700))
        study.act(.cancel, at: time(900))
        XCTAssertEqual(study.sessions.count, 1)
    }

    func testPomodoroLongBreakWaitsAndExcludesBreakTime() throws {
        var study = StudyBook()
        var plan = StudyPlan()
        plan.mode = .pomodoro
        plan.minutes = 1
        plan.cycle = 2
        plan.longBreak = 2
        try study.start(plan, at: base)

        study.settle(at: time(500))
        XCTAssertEqual(study.active?.phase, .shortBreak)
        XCTAssertTrue(study.active?.waiting == true)
        study.act(.skipBreak, at: time(500))
        study.act(.advance, at: time(500))
        study.settle(at: time(560))
        XCTAssertEqual(study.active?.phase, .longBreak)
        study.act(.advance, at: time(560))
        study.settle(at: time(1_000))
        XCTAssertEqual(study.active?.phase, .focus)
        XCTAssertTrue(study.active?.waiting == true)
        XCTAssertEqual(study.sessions.map(\.seconds), [60, 60])
    }

    func testLinkedSessionsCompleteQuestAndManualCorrectionReopensIt() throws {
        let day = QuestDay(base)
        var quest = Quest()
        quest.title = "Study for two hours"
        quest.start = day
        quest.measure = .duration
        quest.target = 120
        var quests = QuestBook()
        try quests.save(quest, today: day)
        let skill = UUID()
        var plan = StudyPlan()
        plan.quests = [quest.id]
        plan.weights = [skill: 100]
        var study = StudyBook()
        for minutes in [45, 45, 30] {
            try study.log(plan: plan, minutes: minutes, ended: base, now: base)
            quests.syncStudy(study.sessions, now: base)
        }

        XCTAssertEqual(quests.total(for: quest, on: day), 120)
        XCTAssertEqual(quests.record(for: quest, on: day)?.status, .complete)
        var progression = Progression()
        progression.reconcile(quests, study: study, now: base)
        progression.reconcile(quests, study: study, now: base)
        XCTAssertEqual(progression.xp(for: skill), 240)
        XCTAssertEqual(progression.ledger.filter { $0.id.hasPrefix("study-") && $0.active }.count, 3)

        let correction = try XCTUnwrap(study.sessions.last)
        try study.correct(correction.id, notes: "Corrected", minutes: 20)
        quests.syncStudy(study.sessions, now: base)
        progression.reconcile(quests, study: study, now: base)
        XCTAssertEqual(quests.total(for: quest, on: day), 110)
        XCTAssertEqual(quests.record(for: quest, on: day)?.status, .open)
        XCTAssertEqual(progression.xp(for: skill), 220)
        XCTAssertFalse(progression.ledger.contains { $0.id.hasPrefix("quest-") && $0.active })
    }
}
