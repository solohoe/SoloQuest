import Foundation
import XCTest
@testable import SoloQuest

final class TaskFocusTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testTaskFocusSnapshotsContextAndPreventsOverlap() throws {
        var profile = Profile()
        let day = QuestDay(start)
        let work = LifeProfile(name: "Work")
        try profile.questBook.saveLifeProfile(work)
        let project = TaskProject(name: "Work plan", lifeProfileID: work.id, privateOnSystemSurfaces: true)
        try profile.questBook.saveProject(project)
        let task = Quest(title: "Prepare report", start: day, projectID: project.id, estimatedMinutes: 30)
        try profile.questBook.save(task, today: day)

        let plan = try profile.taskFocusPlan(for: task.id, mode: .stopwatch, minutes: 30, at: start)
        try profile.study.start(plan, at: start)
        XCTAssertThrowsError(try profile.study.start(StudyPlan(), at: start))
        let data = try JSONEncoder().encode(profile.study)
        profile.study = try JSONDecoder().decode(StudyBook.self, from: data)
        let timer = try XCTUnwrap(profile.study.active)
        XCTAssertNil(FocusAttributes.ContentState(timer: timer, profile: profile).details)
        profile.study.act(.pause, at: start.addingTimeInterval(120))
        profile.study.act(.resume, at: start.addingTimeInterval(86_400))
        let finish = start.addingTimeInterval(86_460)
        profile.study.act(.stop, at: finish)
        profile.reconcileGame(now: finish)

        let session = try XCTUnwrap(profile.study.sessions.first)
        XCTAssertEqual(session.seconds, 180)
        XCTAssertEqual(session.taskFocus?.lifeProfileID, work.id)
        XCTAssertEqual(session.taskFocus?.projectID, project.id)
        XCTAssertEqual(profile.study.trackedSeconds(for: task.id), 180)
        XCTAssertEqual(profile.projectProgress(project, on: QuestDay(finish)).trackedSeconds, 180)
        XCTAssertEqual(profile.reviewTotals(on: QuestDay(finish)).studySeconds, 0)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id.hasPrefix("study-") }.count, 1)
    }

    func testCompleteTaskAtomicallySavesDurationAndReusesReward() throws {
        var profile = Profile()
        let day = QuestDay(start)
        let task = Quest(title: "Practice", start: day, measure: .duration, target: 5)
        try profile.questBook.save(task, today: day)
        let plan = try profile.taskFocusPlan(for: task.id, mode: .stopwatch, minutes: 5, at: start)
        try profile.study.start(plan, at: start)
        let initial = profile
        XCTAssertThrowsError(try profile.completeFocusedTask(task.id, on: day, at: start.addingTimeInterval(60)))
        XCTAssertEqual(profile, initial)

        let finish = start.addingTimeInterval(300)
        try profile.completeFocusedTask(task.id, on: day, at: finish)
        try profile.completeFocusedTask(task.id, on: day, at: finish)
        XCTAssertNil(profile.study.active)
        XCTAssertEqual(profile.study.sessions.count, 1)
        XCTAssertEqual(profile.questBook.record(for: task, on: day)?.status, .complete)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id.hasPrefix("quest-") && $0.active }.count, 1)
        XCTAssertEqual(try ProfileBackup.decode(ProfileBackup.encode(profile)).profile.study.sessions, profile.study.sessions)
    }
}
