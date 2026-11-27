import Foundation
import XCTest
@testable import SoloQuest

final class PlatformIntegrationTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func store() -> ProfileStore {
        ProfileStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    }

    func testWidgetCompletionRejectsStaleDayAndReusesRewards() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let today = QuestDay(now, calendar: calendar)
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: now))
        var quest = Quest()
        quest.title = "Read"
        quest.start = today
        try store.update { try $0.questBook.save(quest, today: today) }

        let first = try store.completeFromWidget(quest.id, expectedDay: today.widgetKey, at: now, calendar: calendar)
        let duplicate = try store.completeFromWidget(quest.id, expectedDay: today.widgetKey, at: now, calendar: calendar)
        let stale = try store.completeFromWidget(quest.id, expectedDay: today.widgetKey, at: tomorrow, calendar: calendar)
        XCTAssertEqual(first.questBook, duplicate.questBook)
        XCTAssertEqual(stale.progression.ledger, first.progression.ledger)
        XCTAssertEqual(WidgetQuestData(profile: stale, at: tomorrow, calendar: calendar).completed, 0)
    }

    func testWidgetRequiresReadyProgressAndOmitsExcusedQuests() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let today = QuestDay(now, calendar: calendar)
        var quest = Quest()
        quest.start = today
        quest.title = "Study"
        quest.measure = .duration
        quest.target = 25
        try store.update { try $0.questBook.save(quest, today: today) }

        let attempted = try store.completeFromWidget(quest.id, expectedDay: today.widgetKey, at: now, calendar: calendar)
        XCTAssertFalse(try XCTUnwrap(WidgetQuestData(profile: attempted, at: now, calendar: calendar).next).actionable)
        XCTAssertTrue(attempted.questBook.records.isEmpty)
        let excused = try store.update { try $0.questBook.setStatus(.excused, for: quest.id, at: now, calendar: calendar) }
        XCTAssertTrue(WidgetQuestData(profile: excused, at: now, calendar: calendar).quests.isEmpty)
    }

    func testActivityPauseAndResumeUsesSamePersistedTimer() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        var plan = StudyPlan()
        plan.mode = .stopwatch
        let setup = try store.update { try $0.study.start(plan, at: now) }
        let timer = try XCTUnwrap(setup.study.active)
        let pauseTime = now.addingTimeInterval(45)
        let paused = try store.controlStudyFromActivity(timer.id, resume: false, at: pauseTime)
        let halted = try XCTUnwrap(paused.study.active)
        XCTAssertTrue(halted.isPaused)
        XCTAssertEqual(halted.accumulated, 45)
        let repeatPause = try store.controlStudyFromActivity(timer.id, resume: false, at: pauseTime.addingTimeInterval(10))
        XCTAssertEqual(repeatPause.study.active, halted)
        let resumed = try store.controlStudyFromActivity(timer.id, resume: true, at: pauseTime.addingTimeInterval(30))
        let running = try XCTUnwrap(resumed.study.active)
        XCTAssertFalse(running.isPaused)
        XCTAssertEqual(running.elapsed(at: pauseTime.addingTimeInterval(45)), 60)
    }

    func testQuietHoursAcrossMidnightAndMasterSwitch() throws {
        var prefs = NotificationPreferences()
        prefs.quiet = true
        let midnight = calendar.startOfDay(for: now)
        func at(_ hour: Int) throws -> Date {
            try XCTUnwrap(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: midnight))
        }
        XCTAssertFalse(prefs.allows(try at(23), calendar: calendar))
        XCTAssertFalse(prefs.allows(try at(7), calendar: calendar))
        XCTAssertTrue(prefs.allows(try at(8), calendar: calendar))
        prefs.dailyReview = true
        XCTAssertFalse(prefs.reviews(after: try at(0), calendar: calendar).isEmpty)
        prefs.enabled = false
        XCTAssertTrue(prefs.reviews(after: try at(0), calendar: calendar).isEmpty)
    }
}
