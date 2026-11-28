import Foundation
import XCTest
@testable import SoloQuest

final class QuickActionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testQuickStudyReusesTheLastSetupAndNeverReplacesARunningSession() throws {
        var profile = Profile()
        let skill = Skill(name: "Networking")
        try profile.progression.saveSkill(skill)
        profile.study.subjects = [StudySubject(name: "Network+")]
        var plan = StudyPlan()
        plan.mode = .stopwatch
        plan.subjectID = profile.study.subjects[0].id
        plan.weights = [skill.id: 100]
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(1_200))

        let quick = profile.quickStudyPlan(minutes: 45, mode: .countdown)
        XCTAssertEqual(quick.minutes, 45)
        XCTAssertEqual(quick.subjectID, plan.subjectID)
        XCTAssertEqual(quick.weights, [skill.id: 100])
        XCTAssertEqual(profile.quickStudyPlan(minutes: 5_000, mode: .countdown).minutes, 1_440)

        XCTAssertTrue(try profile.startQuickStudy(minutes: 45, mode: .countdown, at: now.addingTimeInterval(2_000)))
        let running = try XCTUnwrap(profile.study.active?.id)
        XCTAssertFalse(try profile.startQuickStudy(minutes: 25, mode: .pomodoro, at: now.addingTimeInterval(2_100)))
        XCTAssertEqual(profile.study.active?.id, running)
    }

    func testToggleFocusStartsPausesAndResumes() throws {
        var profile = Profile()
        XCTAssertEqual(try profile.toggleFocus(at: now), "Started a 25-minute focus session.")
        XCTAssertEqual(profile.study.active?.plan.minutes, 25)
        XCTAssertEqual(try profile.toggleFocus(at: now.addingTimeInterval(60)), "Paused focus.")
        XCTAssertEqual(profile.study.active?.isPaused, true)
        XCTAssertEqual(try profile.toggleFocus(at: now.addingTimeInterval(120)), "Resumed focus.")
        XCTAssertEqual(profile.study.active?.isPaused, false)
    }

    func testTodayWidgetDataIncludesStudyTimeAndTheNearestDeadline() throws {
        var profile = Profile()
        let day = QuestDay(now)
        var goal = Quest(title: "Finish course", start: day)
        goal.period = .monthly
        goal.deadline = QuestDay(now.addingTimeInterval(3 * 86_400))
        try profile.questBook.save(goal, today: day)
        var later = Quest(title: "Yearly plan", start: day)
        later.period = .yearly
        later.deadline = QuestDay(now.addingTimeInterval(60 * 86_400))
        try profile.questBook.save(later, today: day)
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(1_500))

        let data = WidgetQuestData(profile: profile, at: now.addingTimeInterval(1_600))
        XCTAssertEqual(data.studySeconds, 1_500)
        XCTAssertEqual(data.nextDeadline, "Finish course · in 3 days")
    }
}
