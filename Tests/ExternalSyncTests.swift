import Foundation
import XCTest
@testable import SoloQuest

final class ExternalSyncTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(_ key: String, title: String = "Block", day: QuestDay? = nil) -> ExportEvent {
        ExportEvent(key: key, day: day ?? QuestDay(now), title: title, start: now, end: now.addingTimeInterval(1_800), notes: "")
    }

    private func link(_ key: String, external: String, fingerprint: String, day: QuestDay? = nil) -> SyncLink {
        SyncLink(id: key, kind: .blockEvent, owner: .soloQuest, externalID: external, fingerprint: fingerprint,
                 day: day ?? QuestDay(now), synced: now)
    }

    func testCalendarPlanLetsSoloQuestOwnExportedEvents() {
        let today = QuestDay(now)
        let past = QuestDay(now.addingTimeInterval(-3 * 86_400))
        let tomorrow = QuestDay(now.addingTimeInterval(86_400))
        let same = event("same")
        let edited = event("edited", title: "Renamed in SoloQuest")
        let missing = event("missing")
        let fresh = event("fresh")
        let links = [
            link("same", external: "E1", fingerprint: same.fingerprint),
            link("edited", external: "E2", fingerprint: event("edited").fingerprint),
            link("missing", external: "E3", fingerprint: missing.fingerprint),
            link("removed", external: "E4", fingerprint: "x", day: tomorrow),
            link("history", external: "E5", fingerprint: "y", day: past),
            link("calendarEdit", external: "E6", fingerprint: event("calendarEdit").fingerprint)
        ]
        let calendarEdit = event("calendarEdit")
        let external = ["E1": same.fingerprint, "E2": event("edited").fingerprint,
                        "E4": "x", "E5": "y", "E6": "changed in Calendar"]
        let plan = SyncPlanner.calendar(desired: [same, edited, missing, fresh, calendarEdit], links: links,
                                        external: external, today: today)
        XCTAssertEqual(plan.operations, [
            .update(externalID: "E6", calendarEdit),
            .update(externalID: "E2", edited),
            .create(fresh),
            .create(missing),
            .delete(externalID: "E4", key: "removed")
        ])
        XCTAssertEqual(plan.replaced, ["calendarEdit"])
    }

    func testExportedBlocksRoundTripWithoutChangesAndHidePrivateProjects() throws {
        var book = QuestBook()
        book.updateSyncSettings { $0.exportBlocks = true; $0.horizonDays = 3 }
        var project = TaskProject(name: "Secret")
        project.privateOnSystemSurfaces = true
        try book.saveProject(project)
        try book.saveBlock(TimeBlock(title: "Deep work", day: QuestDay(now), startMinute: 9 * 60, minutes: 60,
                                     recurrence: .everyDay, notes: "Chapter 3"))
        try book.saveBlock(TimeBlock(title: "Hidden", day: QuestDay(now), startMinute: 14 * 60, minutes: 30,
                                     projectID: project.id, notes: "Do not show"))
        let desired = book.exportEvents(from: now)
        XCTAssertEqual(desired.filter { $0.title == "Deep work" }.count, 3)
        let hidden = try XCTUnwrap(desired.first { $0.title == "Focus block" })
        XCTAssertEqual(hidden.notes, "")
        XCTAssertFalse(desired.contains { $0.title == "Hidden" })

        let saved = Dictionary(uniqueKeysWithValues: desired.enumerated().map { ($0.element.key, "E\($0.offset)") })
        book.applyCalendarResults(desired, saved: saved, deleted: [], now: now)
        XCTAssertEqual(book.externalSyncState.links.count, desired.count)
        let external = Dictionary(uniqueKeysWithValues: book.externalSyncState.links.map { ($0.externalID, $0.fingerprint) })
        let replay = SyncPlanner.calendar(desired: book.exportEvents(from: now), links: book.externalSyncState.links,
                                          external: external, today: QuestDay(now))
        XCTAssertTrue(replay.operations.isEmpty)

        book.applyCalendarResults(desired, saved: [:], deleted: [desired[0].key], now: now)
        XCTAssertEqual(book.externalSyncState.links.count, desired.count - 1)
    }

    func testRemindersOwnInboxItemsUntilSoloQuestHandlesThem() throws {
        var book = QuestBook()
        book.updateSyncSettings { $0.importReminders = true }
        let first = ExternalReminder(id: "R1", title: "Call the bank", completed: false)
        let second = ExternalReminder(id: "R2", title: "Buy stamps", completed: false)
        var plan = SyncPlanner.reminders([first, second], links: [], captures: [], completeHandled: true)
        XCTAssertEqual(plan.newCaptures.map(\.id), ["R1", "R2"])
        book.applyReminderPlan(plan, now: now)
        XCTAssertEqual(book.lifeWorkspace.captures.map(\.text), ["Call the bank", "Buy stamps"])
        plan = SyncPlanner.reminders([first, second], links: book.externalSyncState.links,
                                     captures: book.lifeWorkspace.captures, completeHandled: true)
        XCTAssertEqual(plan, ReminderPlan())

        let renamed = ExternalReminder(id: "R1", title: "Call the bank today", completed: false)
        let done = ExternalReminder(id: "R2", title: "Buy stamps", completed: true)
        plan = SyncPlanner.reminders([renamed, done], links: book.externalSyncState.links,
                                     captures: book.lifeWorkspace.captures, completeHandled: true)
        book.applyReminderPlan(plan, now: now)
        XCTAssertEqual(book.lifeWorkspace.captures.map(\.text), ["Call the bank today"])
        XCTAssertEqual(book.externalSyncState.links.map(\.externalID), ["R1"])

        let capture = try XCTUnwrap(book.lifeWorkspace.captures.first)
        try book.convertCapture(capture.id, to: Quest(title: capture.text, start: QuestDay(now)), today: QuestDay(now))
        let keep = SyncPlanner.reminders([renamed], links: book.externalSyncState.links,
                                         captures: book.lifeWorkspace.captures, completeHandled: false)
        XCTAssertEqual(keep.completeReminders, [])
        plan = SyncPlanner.reminders([renamed], links: book.externalSyncState.links,
                                     captures: book.lifeWorkspace.captures, completeHandled: true)
        XCTAssertEqual(plan.completeReminders, ["R1"])
        XCTAssertEqual(plan.newCaptures, [])
        book.applyReminderPlan(plan, now: now)
        XCTAssertTrue(book.externalSyncState.links.isEmpty)
        XCTAssertEqual(book.quests.map(\.title), ["Call the bank today"])
    }

    func testSettingsClampAndBackupsLeaveOutImportedEvents() throws {
        var profile = Profile()
        profile.questBook.updateSyncSettings { $0.importEvents = true; $0.horizonDays = 500 }
        XCTAssertEqual(profile.questBook.externalSyncState.settings.horizonDays, 60)
        let busy = ExternalEvent(id: "X@1", title: "Dentist", start: now, end: now.addingTimeInterval(3_600),
                                 allDay: false, calendarTitle: "Personal")
        profile.questBook.finishSync(events: [busy], notices: ["Done"], now: now)
        XCTAssertEqual(profile.questBook.externalEvents(on: QuestDay(now)), [busy])
        profile.questBook.applyCalendarResults([event("k")], saved: ["k": "E1"], deleted: [], now: now)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.questBook.externalSyncState.events, [])
        XCTAssertEqual(restored.questBook.externalSyncState.links, profile.questBook.externalSyncState.links)
        XCTAssertEqual(restored.questBook.externalSyncState.settings, profile.questBook.externalSyncState.settings)

        profile.questBook.updateSyncSettings { $0.importEvents = false }
        XCTAssertTrue(profile.questBook.externalSyncState.events.isEmpty)
    }
}
