import Foundation
import XCTest
@testable import SoloQuest

final class ConsistencyTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }
    /// Friday, 15 January 2027 at 08:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date { now.addingTimeInterval(Double(offset) * 86_400) }

    private func log(_ minutes: Int, at date: Date, subject: UUID?, into book: inout StudyBook) throws {
        var plan = StudyPlan()
        plan.mode = .stopwatch
        plan.subjectID = subject
        try book.start(plan, at: date)
        book.act(.stop, at: date.addingTimeInterval(Double(minutes * 60)), calendar: calendar)
    }

    func testExamPaceFollowsStudyForItsSubject() throws {
        var study = StudyBook()
        let subject = StudySubject(name: "Network+")
        study.subjects = [subject]
        var exam = StudyExam(name: "Network+", date: QuestDay(day(10), calendar: calendar), targetHours: 10, subjectID: subject.id)
        exam.created = day(-10)
        try study.saveExam(exam, today: QuestDay(now, calendar: calendar))
        XCTAssertThrowsError(try study.saveExam(StudyExam(name: " ", date: QuestDay(day(5), calendar: calendar))))
        XCTAssertThrowsError(try study.saveExam(StudyExam(name: "Old", date: QuestDay(day(-1), calendar: calendar)),
                                                today: QuestDay(now, calendar: calendar)))

        try log(120, at: day(-5), subject: subject.id, into: &study)
        try log(300, at: day(-4), subject: nil, into: &study)
        var progress = study.progress(for: exam, now: now, calendar: calendar)
        XCTAssertEqual(progress.studiedMinutes, 120, "Other subjects don't count")
        XCTAssertEqual(progress.daysLeft, 10)
        XCTAssertEqual(progress.minutesPerDay, 48)
        XCTAssertEqual(progress.pace, .behind)

        try log(240, at: day(-1), subject: subject.id, into: &study)
        progress = study.progress(for: exam, now: now, calendar: calendar)
        XCTAssertEqual(progress.pace, .ahead)
        try log(300, at: now, subject: subject.id, into: &study)
        XCTAssertEqual(study.progress(for: exam, now: now.addingTimeInterval(20_000), calendar: calendar).pace, .reached)
        XCTAssertEqual(study.nextExam(now: now, calendar: calendar)?.id, exam.id)

        var profile = Profile()
        profile.study = study
        profile.study.active = nil
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.study.examList, study.examList)
    }

    func testWeeklyPlanningCarriesOrDropsLastWeeksGoals() throws {
        var book = QuestBook()
        let lastWeek = QuestDay(day(-7), calendar: calendar)
        var carry = Quest(title: "Read 3 chapters", start: lastWeek)
        carry.period = .weekly
        carry.deadline = QuestDay(day(-5), calendar: calendar)
        var drop = Quest(title: "Clean the garage", start: lastWeek)
        drop.period = .weekly
        drop.deadline = QuestDay(day(-5), calendar: calendar)
        try book.save(carry, today: lastWeek)
        try book.save(drop, today: lastWeek)
        let today = QuestDay(now, calendar: calendar)

        XCTAssertTrue(book.needsWeeklyPlan(today: today, calendar: calendar))
        XCTAssertEqual(Set(book.unfinishedWeeklyGoals(today: today, calendar: calendar).map(\.id)), [carry.id, drop.id])
        try book.carryGoalToThisWeek(carry.id, today: today, calendar: calendar)
        try book.dropGoal(drop.id, at: now, calendar: calendar)
        XCTAssertTrue(book.unfinishedWeeklyGoals(today: today, calendar: calendar).isEmpty)
        XCTAssertEqual(book.quests.first { $0.id == carry.id }?.deadline, QuestDay(day(2), calendar: calendar))
        XCTAssertEqual(book.record(for: drop, on: today)?.status, .skipped)

        book.markWeekPlanned(today: today, calendar: calendar)
        XCTAssertFalse(book.needsWeeklyPlan(today: QuestDay(day(2), calendar: calendar), calendar: calendar))
        XCTAssertTrue(book.needsWeeklyPlan(today: QuestDay(day(3), calendar: calendar), calendar: calendar))
    }

    func testRestDaysAreEarnedAndProtectAMissedDay() throws {
        var book = QuestBook()
        let start = QuestDay(day(-9), calendar: calendar)
        var habit = Quest(title: "Meditate", start: start)
        habit.recurrence = .everyDay
        try book.save(habit, today: start)
        habit = try XCTUnwrap(book.quests.first)
        let today = QuestDay(now, calendar: calendar)
        for offset in [-9, -8, -7, -6, -5, -4, -3] {
            try book.setStatus(.complete, for: habit.id, at: day(offset), calendar: calendar)
        }
        XCTAssertEqual(book.restDaysAvailable, 1)
        try book.setStatus(.complete, for: habit.id, at: day(-1), calendar: calendar)
        XCTAssertEqual(book.currentStreak(for: habit, through: today, calendar: calendar), 1)

        let missed = try XCTUnwrap(book.protectableDay(for: habit, today: today, calendar: calendar))
        XCTAssertEqual(missed, QuestDay(day(-2), calendar: calendar))
        try book.protectStreak(habit.id, on: missed, at: now, calendar: calendar)
        XCTAssertEqual(book.currentStreak(for: habit, through: today, calendar: calendar), 8)
        XCTAssertEqual(book.restDaysAvailable, 0)
        XCTAssertNil(book.protectableDay(for: habit, today: today, calendar: calendar))
        XCTAssertThrowsError(try book.protectStreak(habit.id, on: missed, at: now, calendar: calendar))

        var fresh = Quest(title: "Stretch", start: today)
        fresh.recurrence = .everyDay
        try book.save(fresh, today: today)
        XCTAssertNil(book.protectableDay(for: book.quests[1], today: QuestDay(day(2), calendar: calendar), calendar: calendar),
                     "Nothing to protect before the first completion")
    }
}
