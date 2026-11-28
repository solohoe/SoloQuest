import Foundation
import XCTest
@testable import SoloQuest

final class ProductivityExtrasTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }
    /// Friday, 15 January 2027 at 08:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date { now.addingTimeInterval(Double(offset) * 86_400) }

    // MARK: Quick add

    func testQuickAddReadsTimesRepeatsPriorityAndTags() {
        var plan = CaptureSuggestion.parse("Gym at 6pm every Monday !high #Fitness", at: now, calendar: calendar)
        XCTAssertEqual(plan.title, "Gym")
        XCTAssertEqual(plan.time, 18 * 60)
        XCTAssertEqual(plan.recurrence, .weekdays)
        XCTAssertEqual(plan.weekday, 2)
        XCTAssertEqual(plan.priority, .high)
        XCTAssertEqual(plan.tag, "Fitness")

        plan = CaptureSuggestion.parse("Call mom tomorrow 7:30pm", at: now, calendar: calendar)
        XCTAssertEqual(plan.title, "Call mom")
        XCTAssertEqual(plan.time, 19 * 60 + 30)
        XCTAssertEqual(plan.start, QuestDay(day(1), calendar: calendar))

        plan = CaptureSuggestion.parse("Standup at 9 weekdays", at: now, calendar: calendar)
        XCTAssertEqual(plan.time, 9 * 60)
        XCTAssertEqual(plan.recurrence, .workdays)
        XCTAssertEqual(plan.title, "Standup")

        plan = CaptureSuggestion.parse("Read for 2 hours on Monday", at: now, calendar: calendar)
        XCTAssertEqual(plan.minutes, 120)
        XCTAssertEqual(plan.start, QuestDay(day(3), calendar: calendar))
        XCTAssertEqual(plan.title, "Read")

        plan = CaptureSuggestion.parse("Buy 6 eggs", at: now, calendar: calendar)
        XCTAssertEqual(plan.title, "Buy 6 eggs")
        XCTAssertNil(plan.time)

        plan = CaptureSuggestion.parse("Lunch at noon !!!", at: now, calendar: calendar)
        XCTAssertEqual(plan.time, 12 * 60)
        XCTAssertEqual(plan.priority, .critical)
    }

    func testQuickAddTasksMatchProjectsAndSetTimeReminders() throws {
        var book = QuestBook()
        let project = TaskProject(name: "Home Gym")
        try book.saveProject(project)
        let plan = CaptureSuggestion.parse("Leg day at 6:15am #homegym !low", at: now, calendar: calendar)
        let task = plan.task(period: .daily, profile: nil, projects: book.allProjects)
        XCTAssertEqual(task.projectID, project.id)
        XCTAssertEqual(task.time, 6 * 60 + 15)
        XCTAssertEqual(task.reminder, QuestReminder(hour: 6, minute: 15))
        XCTAssertEqual(task.priorityLevel, .low)
        XCTAssertFalse(task.priority)

        let unmatched = CaptureSuggestion.parse("Stretch #mobility", at: now, calendar: calendar)
            .task(period: .daily, profile: nil, projects: book.allProjects)
        XCTAssertNil(unmatched.projectID)
        XCTAssertEqual(unmatched.category, "mobility")

        var profile = Profile()
        profile.questBook = book
        try profile.questBook.save(task, today: QuestDay(now))
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.questBook.quests.first?.time, 6 * 60 + 15)
    }

    // MARK: Habit streaks

    func testHabitStreaksCountDoneDaysAndIgnoreExcusedOnes() throws {
        var book = QuestBook()
        let start = QuestDay(day(-6), calendar: calendar)
        var habit = Quest(title: "Meditate", start: start)
        habit.recurrence = .everyDay
        try book.save(habit, today: start)
        for offset in [-6, -5, -3, -1] {
            try book.setStatus(.complete, for: habit.id, at: day(offset), calendar: calendar)
        }
        try book.setStatus(.excused, for: habit.id, at: day(-2), calendar: calendar)
        let today = QuestDay(now, calendar: calendar)
        habit = try XCTUnwrap(book.quests.first { $0.id == habit.id }, "Use the saved task, which holds its schedule")

        XCTAssertEqual(book.currentStreak(for: habit, through: today, calendar: calendar), 2, "Missing day -4 ends the run")
        try book.setStatus(.complete, for: habit.id, at: day(-4), calendar: calendar)
        XCTAssertEqual(book.currentStreak(for: habit, through: today, calendar: calendar), 5, "Excused days and an open today don't break it")
        try book.setStatus(.complete, for: habit.id, at: now, calendar: calendar)
        let stats = book.habitStats(for: habit, through: today, calendar: calendar)
        XCTAssertEqual(stats.current, 6)
        XCTAssertEqual(stats.best, 6)
        XCTAssertEqual(stats.doneLast30, 6)
        XCTAssertEqual(stats.scheduledLast30, 6)
        XCTAssertEqual(stats.days[QuestDay(day(-2), calendar: calendar)], .excused)

        var oneOff = Quest(title: "Dentist", start: start)
        oneOff.recurrence = .once
        XCTAssertEqual(book.currentStreak(for: oneOff, through: today, calendar: calendar), 0)
    }

    // MARK: Automatic backups

    func testAutomaticBackupsRunOnScheduleAndKeepTheNewestFive() throws {
        XCTAssertTrue(AutoBackup.isDue(last: nil, now: now, frequency: .weekly))
        XCTAssertFalse(AutoBackup.isDue(last: day(-3), now: now, frequency: .weekly))
        XCTAssertTrue(AutoBackup.isDue(last: day(-7), now: now, frequency: .weekly))
        XCTAssertFalse(AutoBackup.isDue(last: now.addingTimeInterval(-60), now: now, frequency: .daily, calendar: calendar))
        XCTAssertTrue(AutoBackup.isDue(last: day(-1), now: now, frequency: .daily, calendar: calendar))
        XCTAssertFalse(AutoBackup.isDue(last: nil, now: now, frequency: .off))

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("keep me".utf8).write(to: folder.appending(path: "notes.txt"))
        var profile = Profile()
        profile.characterName = "Rowan"
        for offset in 0..<7 {
            try AutoBackup.write(profile, to: folder, now: day(offset), calendar: calendar)
        }
        try AutoBackup.write(profile, to: folder, now: day(6).addingTimeInterval(60), calendar: calendar)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
        XCTAssertEqual(names.filter { $0.hasPrefix(AutoBackup.prefix) }.count, 5)
        XCTAssertTrue(names.contains("notes.txt"), "Pruning only removes SoloQuest backups")
        XCTAssertTrue(names.contains(AutoBackup.fileName(for: day(6), calendar: calendar)))
        XCTAssertFalse(names.contains(AutoBackup.fileName(for: day(0), calendar: calendar)))

        let data = try Data(contentsOf: folder.appending(path: AutoBackup.fileName(for: day(6), calendar: calendar)))
        XCTAssertEqual(try ProfileBackup.decode(data).profile.characterName, "Rowan")
    }
}
