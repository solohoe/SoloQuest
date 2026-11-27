import Foundation
import XCTest
@testable import SoloQuest

final class ProjectTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDependenciesBlockUntilPrerequisiteCompletesAndRejectCycles() throws {
        var book = QuestBook()
        let project = TaskProject(name: "Home upgrade")
        try book.saveProject(project)
        var first = Quest(title: "Measure", start: QuestDay(now), recurrence: .once, projectID: project.id)
        let second = Quest(title: "Order supplies", start: QuestDay(now), recurrence: .once,
                           projectID: project.id, prerequisiteIDs: [first.id])
        try book.save(first, today: QuestDay(now))
        try book.save(second, today: QuestDay(now))
        XCTAssertThrowsError(try book.setStatus(.complete, for: second.id, at: now)) { error in
            guard case ProjectError.blocked = error else { return XCTFail("Expected blocked") }
        }
        first.prerequisiteIDs = [second.id]
        XCTAssertThrowsError(try book.save(first, today: QuestDay(now))) { error in
            guard case ProjectError.cycle = error else { return XCTFail("Expected cycle") }
        }
        try book.setStatus(.complete, for: first.id, at: now)
        try book.setStatus(.complete, for: second.id, at: now)
        XCTAssertEqual(book.record(for: second, on: QuestDay(now))?.status, .complete)
    }

    func testMovingCardsAndRemovingColumnsPreservesTaskState() throws {
        var profile = Profile()
        var project = TaskProject(name: "Planning")
        try profile.questBook.saveProject(project)
        let task = Quest(title: "Draft", start: QuestDay(now), projectID: project.id)
        try profile.questBook.save(task, today: QuestDay(now))
        try profile.questBook.setStatus(.complete, for: task.id, at: now)
        let target = try XCTUnwrap(project.columns.last)
        try profile.questBook.moveOnBoard(task.id, projectID: project.id, columnID: target.id)
        XCTAssertEqual(profile.questBook.quests.first?.projectColumnID, target.id)
        project.columns.removeLast()
        try profile.questBook.saveProject(project)
        XCTAssertNil(profile.questBook.quests.first?.projectColumnID)
        XCTAssertEqual(profile.questBook.record(for: task, on: QuestDay(now))?.status, .complete)
        XCTAssertEqual(try ProfileBackup.decode(ProfileBackup.encode(profile)).profile.questBook, profile.questBook)
    }

    func testPrivateProjectTasksStayOutOfWidgetsAndFocusCountsOnce() throws {
        var profile = Profile()
        let project = TaskProject(name: "Private", privateOnSystemSurfaces: true, estimateMinutes: 200)
        try profile.questBook.saveProject(project)
        let first = Quest(title: "First", start: QuestDay(now), projectID: project.id)
        let second = Quest(title: "Second", start: QuestDay(now), projectID: project.id)
        for task in [first, second] { try profile.questBook.save(task, today: QuestDay(now)) }
        XCTAssertTrue(WidgetQuestData(profile: profile, at: now).quests.isEmpty)
        var plan = StudyPlan()
        plan.quests = [first.id, second.id]
        try profile.study.log(plan: plan, minutes: 30, ended: now, now: now)
        let progress = profile.projectProgress(project, on: QuestDay(now))
        XCTAssertEqual(progress.trackedSeconds, 1_800)
        XCTAssertEqual(progress.plannedMinutes, 200)
    }
}
