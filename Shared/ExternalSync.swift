import Foundation

/// Which side may change a synced item. The owner always wins when the two sides disagree.
enum SyncOwner: String, Codable {
    case soloQuest, external
}

enum SyncItemKind: String, Codable {
    case blockEvent, reminderCapture
}

struct ExternalSyncSettings: Codable, Equatable {
    var exportBlocks = false
    var exportCalendarID: String?
    var importEvents = false
    var importCalendarIDs: [String] = []
    var importReminders = false
    var reminderListID: String?
    var completeHandledReminders = true
    var horizonDays = 14

    var anyEnabled: Bool { exportBlocks || importEvents || importReminders }
}

struct SyncLink: Codable, Equatable, Identifiable {
    /// The local key: a time block occurrence or an inbox capture.
    var id: String
    var kind: SyncItemKind
    var owner: SyncOwner
    var externalID: String
    var fingerprint: String
    var day: QuestDay?
    var synced: Date
}

struct ExternalEvent: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var calendarTitle: String
}

struct ExternalSyncState: Codable, Equatable {
    var settings = ExternalSyncSettings()
    var links: [SyncLink] = []
    var events: [ExternalEvent] = []
    var lastSync: Date?
    var notices: [String] = []
}

struct ExportEvent: Equatable {
    var key: String
    var day: QuestDay
    var title: String
    var start: Date
    var end: Date
    var notes: String

    var fingerprint: String { SyncFingerprint.event(title: title, start: start, end: end, notes: notes) }
}

enum SyncFingerprint {
    static func event(title: String, start: Date, end: Date, notes: String?) -> String {
        "\(title)|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))|\(notes ?? "")"
    }
}

enum CalendarOperation: Equatable {
    case create(ExportEvent)
    case update(externalID: String, ExportEvent)
    case delete(externalID: String, key: String)
}

struct CalendarPlan: Equatable {
    var operations: [CalendarOperation] = []
    /// Keys whose Calendar copy was edited outside SoloQuest and will be replaced.
    var replaced: [String] = []
}

struct ExternalReminder: Equatable {
    var id: String
    var title: String
    var completed: Bool
}

struct RenamedCapture: Equatable {
    var captureID: UUID
    var title: String
}

struct ReminderPlan: Equatable {
    var newCaptures: [ExternalReminder] = []
    var renamedCaptures: [RenamedCapture] = []
    var removedCaptures: [UUID] = []
    var completeReminders: [String] = []
    var releasedLinks: [String] = []
}

enum SyncPlanner {
    /// SoloQuest owns exported events: missing copies are recreated and outside edits are replaced.
    /// Past occurrences are left untouched so Calendar keeps its history.
    static func calendar(desired: [ExportEvent], links: [SyncLink], external: [String: String], today: QuestDay) -> CalendarPlan {
        var plan = CalendarPlan()
        let owned = links.filter { $0.kind == .blockEvent && $0.owner == .soloQuest }
        let byKey = Dictionary(owned.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let wanted = Set(desired.map(\.key))
        for event in desired.sorted(by: { $0.key < $1.key }) {
            guard let link = byKey[event.key], let current = external[link.externalID] else {
                plan.operations.append(.create(event))
                continue
            }
            if current != link.fingerprint {
                plan.replaced.append(event.key)
                plan.operations.append(.update(externalID: link.externalID, event))
            } else if link.fingerprint != event.fingerprint {
                plan.operations.append(.update(externalID: link.externalID, event))
            }
        }
        for link in owned.sorted(by: { $0.id < $1.id }) where !wanted.contains(link.id) {
            guard (link.day ?? today) >= today, external[link.externalID] != nil else { continue }
            plan.operations.append(.delete(externalID: link.externalID, key: link.id))
        }
        return plan
    }

    /// Reminders owns imported items while they sit in the inbox. Once a capture leaves the inbox,
    /// ownership passes to SoloQuest and the reminder can be completed.
    static func reminders(_ reminders: [ExternalReminder], links: [SyncLink], captures: [CaptureItem],
                          completeHandled: Bool) -> ReminderPlan {
        var plan = ReminderPlan()
        let byExternal = Dictionary(reminders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let captureIDs = Dictionary(captures.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let linked = links.filter { $0.kind == .reminderCapture && $0.owner == .external }
        let linkedExternal = Set(linked.map(\.externalID))
        for link in linked.sorted(by: { $0.id < $1.id }) {
            let captureKey = String(link.id.dropFirst("capture:".count))
            let reminder = byExternal[link.externalID]
            if let capture = captureIDs[captureKey] {
                guard let reminder, !reminder.completed else {
                    plan.removedCaptures.append(capture.id)
                    plan.releasedLinks.append(link.id)
                    continue
                }
                if reminder.title != capture.text { plan.renamedCaptures.append(RenamedCapture(captureID: capture.id, title: reminder.title)) }
            } else {
                if completeHandled, let reminder, !reminder.completed { plan.completeReminders.append(reminder.id) }
                plan.releasedLinks.append(link.id)
            }
        }
        plan.newCaptures = reminders.filter { !$0.completed && !linkedExternal.contains($0.id) }.sorted { $0.id < $1.id }
        return plan
    }
}

extension QuestBook {
    var externalSyncState: ExternalSyncState { externalSync ?? ExternalSyncState() }

    /// Time block occurrences to mirror in Calendar. Private projects export as a generic busy block.
    func exportEvents(from now: Date, calendar: Calendar = QuestDay.calendar) -> [ExportEvent] {
        let days = externalSyncState.settings.horizonDays
        let today = QuestDay(now, calendar: calendar)
        let privateProjects = Set(allProjects.filter(\.privateOnSystemSurfaces).map(\.id))
        let tasks = Dictionary(uniqueKeysWithValues: quests.map { ($0.id, $0) })
        var events: [ExportEvent] = []
        for offset in 0..<max(1, days) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today.date(in: calendar) ?? now) else { continue }
            let day = QuestDay(date, calendar: calendar)
            for block in timeBlocks where block.occurs(on: day, calendar: calendar) {
                guard let start = TimeBlock.clock(block.startMinute, on: day, calendar: calendar),
                      let end = TimeBlock.clock(block.startMinute + block.minutes, on: day, calendar: calendar) else { continue }
                let project = block.taskID.flatMap { tasks[$0]?.projectID } ?? block.projectID
                let hidden = project.map(privateProjects.contains) ?? false
                events.append(ExportEvent(key: "block:\(block.id.uuidString):\(day.widgetKey)", day: day,
                                          title: hidden ? "Focus block" : block.title, start: start, end: end,
                                          notes: hidden ? "" : block.notes))
            }
        }
        return events
    }

    func externalEvents(on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> [ExternalEvent] {
        guard let start = day.date(in: calendar), let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return externalSyncState.events.filter { $0.start < end && $0.end > start }.sorted { $0.start < $1.start }
    }

    mutating func updateSyncSettings(_ change: (inout ExternalSyncSettings) -> Void) {
        var state = externalSyncState
        change(&state.settings)
        state.settings.horizonDays = min(60, max(1, state.settings.horizonDays))
        if !state.settings.importEvents { state.events = [] }
        externalSync = state
    }

    /// Records the Calendar results of a plan. Created and updated events store the fingerprint Calendar now holds.
    mutating func applyCalendarResults(_ desired: [ExportEvent], saved: [String: String], deleted: Set<String>, now: Date) {
        var state = externalSyncState
        let byKey = Dictionary(desired.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        state.links.removeAll { $0.kind == .blockEvent && (deleted.contains($0.id) || saved[$0.id] != nil) }
        for (key, externalID) in saved.sorted(by: { $0.key < $1.key }) {
            guard let event = byKey[key] else { continue }
            state.links.append(SyncLink(id: key, kind: .blockEvent, owner: .soloQuest, externalID: externalID,
                                        fingerprint: event.fingerprint, day: event.day, synced: now))
        }
        let cutoff = QuestDay(now.addingTimeInterval(-30 * 86_400))
        state.links.removeAll { $0.kind == .blockEvent && ($0.day ?? cutoff) < cutoff }
        externalSync = state
    }

    mutating func applyReminderPlan(_ plan: ReminderPlan, now: Date) {
        var state = externalSyncState
        var workspace = lifeWorkspace
        let removed = Set(plan.removedCaptures)
        workspace.captures.removeAll { removed.contains($0.id) }
        for rename in plan.renamedCaptures {
            if let index = workspace.captures.firstIndex(where: { $0.id == rename.captureID }) {
                workspace.captures[index].text = String(rename.title.prefix(1_000))
            }
        }
        let released = Set(plan.releasedLinks)
        state.links.removeAll { released.contains($0.id) }
        for reminder in plan.newCaptures {
            let text = reminder.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let capture = CaptureItem(text: String(text.prefix(1_000)), created: now, lifeProfileID: workspace.activeProfileID)
            workspace.captures.append(capture)
            state.links.append(SyncLink(id: "capture:" + capture.id.uuidString, kind: .reminderCapture, owner: .external,
                                        externalID: reminder.id, fingerprint: text, day: nil, synced: now))
        }
        self.workspace = workspace
        externalSync = state
    }

    mutating func finishSync(events: [ExternalEvent]?, notices: [String], now: Date) {
        var state = externalSyncState
        if let events { state.events = Array(events.prefix(2_000)) }
        state.notices = Array(notices.prefix(20))
        state.lastSync = now
        externalSync = state
    }

    mutating func forgetExportedEvents(_ keys: Set<String>) {
        var state = externalSyncState
        state.links.removeAll { $0.kind == .blockEvent && keys.contains($0.id) }
        externalSync = state
    }
}
