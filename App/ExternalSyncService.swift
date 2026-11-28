import EventKit
import Foundation

struct ExternalCalendar: Identifiable, Equatable {
    let id: String
    let title: String
    let writable: Bool
}

enum ExternalAccess {
    case granted, denied, notDetermined
}

/// Reads and writes Calendar and Reminders. Every ownership decision comes from SyncPlanner.
@MainActor
final class ExternalSyncService {
    static let shared = ExternalSyncService()
    static let calendarName = "SoloQuest"

    private let store = EKEventStore()
    private(set) var running = false

    func access(_ type: EKEntityType) -> ExternalAccess {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess(_ type: EKEntityType) async -> Bool {
        do {
            let granted = type == .event ? try await store.requestFullAccessToEvents()
                : try await store.requestFullAccessToReminders()
            if granted { store.reset() }
            return granted
        } catch {
            return false
        }
    }

    func calendars(_ type: EKEntityType) -> [ExternalCalendar] {
        guard access(type) == .granted else { return [] }
        return store.calendars(for: type).map {
            ExternalCalendar(id: $0.calendarIdentifier, title: $0.title, writable: $0.allowsContentModifications)
        }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func sync(_ model: ProfileModel, now: Date = .now) async {
        let book = model.profile.questBook
        let state = book.externalSyncState
        let settings = state.settings
        guard settings.anyEnabled, !running else { return }
        running = true
        defer { running = false }
        var notices: [String] = []

        var exportCalendarID = settings.exportCalendarID
        var calendarResult: (desired: [ExportEvent], saved: [String: String], deleted: Set<String>)?
        if settings.exportBlocks {
            if access(.event) == .granted, let target = exportCalendar(settings.exportCalendarID) {
                exportCalendarID = target.calendarIdentifier
                calendarResult = exportBlocks(book: book, links: state.links, to: target, now: now, notices: &notices)
            } else {
                notices.append("Allow full Calendar access to add time blocks to Calendar.")
            }
        }

        var imported: [ExternalEvent]?
        if settings.importEvents {
            if access(.event) == .granted {
                let own = Set(state.links.map(\.externalID)).union(calendarResult.map { Array($0.saved.values) } ?? [])
                imported = importEvents(settings: settings, excluding: own, exportCalendarID: exportCalendarID, now: now)
            } else {
                notices.append("Allow full Calendar access to show Calendar events.")
            }
        }

        var reminderPlan: ReminderPlan?
        if settings.importReminders {
            if access(.reminder) == .granted,
               let listID = settings.reminderListID ?? store.defaultCalendarForNewReminders()?.calendarIdentifier,
               let list = store.calendar(withIdentifier: listID) {
                reminderPlan = await reminders(in: list, book: book, links: state.links, settings: settings)
            } else {
                notices.append("Allow full Reminders access and choose a list to import reminders.")
            }
        }

        _ = model.changeQuests { book in
            if let calendarResult {
                book.applyCalendarResults(calendarResult.desired, saved: calendarResult.saved,
                                          deleted: calendarResult.deleted, now: now)
            }
            if exportCalendarID != settings.exportCalendarID {
                book.updateSyncSettings { $0.exportCalendarID = exportCalendarID }
            }
            if let reminderPlan { book.applyReminderPlan(reminderPlan, now: now) }
            book.finishSync(events: imported, notices: notices, now: now)
        }
    }

    /// Removes every event SoloQuest created, then forgets the links.
    func removeExportedEvents(_ model: ProfileModel) {
        guard access(.event) == .granted else { return }
        let links = model.profile.questBook.externalSyncState.links.filter { $0.kind == .blockEvent && $0.owner == .soloQuest }
        for link in links {
            if let event = store.event(withIdentifier: link.externalID) {
                try? store.remove(event, span: .thisEvent, commit: false)
            }
        }
        do {
            try store.commit()
            let keys = Set(links.map(\.id))
            _ = model.changeQuests { $0.forgetExportedEvents(keys) }
        } catch {
            store.reset()
            model.problem = "Calendar couldn’t remove the SoloQuest events. Try again."
        }
    }

    private func exportBlocks(book: QuestBook, links: [SyncLink], to target: EKCalendar, now: Date,
                              notices: inout [String]) -> (desired: [ExportEvent], saved: [String: String], deleted: Set<String>)? {
        let desired = book.exportEvents(from: now)
        var external: [String: String] = [:]
        for link in links where link.kind == .blockEvent {
            if let event = store.event(withIdentifier: link.externalID) {
                external[link.externalID] = SyncFingerprint.event(title: event.title ?? "", start: event.startDate,
                                                                  end: event.endDate, notes: event.notes)
            }
        }
        let plan = SyncPlanner.calendar(desired: desired, links: links, external: external, today: QuestDay(now))
        var saved: [String: String] = [:]
        var created: [(key: String, event: EKEvent)] = []
        var deleted = Set<String>()
        for operation in plan.operations {
            switch operation {
            case .create(let item):
                let event = EKEvent(eventStore: store)
                event.calendar = target
                fill(event, with: item)
                if (try? store.save(event, span: .thisEvent, commit: false)) != nil { created.append((item.key, event)) }
            case .update(let externalID, let item):
                guard let event = store.event(withIdentifier: externalID) else { continue }
                fill(event, with: item)
                if (try? store.save(event, span: .thisEvent, commit: false)) != nil { saved[item.key] = externalID }
            case .delete(let externalID, let key):
                if let event = store.event(withIdentifier: externalID) {
                    try? store.remove(event, span: .thisEvent, commit: false)
                }
                deleted.insert(key)
            }
        }
        do {
            try store.commit()
        } catch {
            store.reset()
            notices.append("Calendar couldn’t save your time blocks. SoloQuest will try again next time.")
            return nil
        }
        for entry in created {
            if let id = entry.event.eventIdentifier { saved[entry.key] = id }
        }
        if !plan.replaced.isEmpty {
            notices.append("\(plan.replaced.count) Calendar edits were replaced by your SoloQuest time blocks.")
        }
        return (desired, saved, deleted)
    }

    private func fill(_ event: EKEvent, with item: ExportEvent) {
        event.title = item.title
        event.startDate = item.start
        event.endDate = item.end
        event.isAllDay = false
        event.notes = item.notes.isEmpty ? nil : item.notes
    }

    private func importEvents(settings: ExternalSyncSettings, excluding own: Set<String>, exportCalendarID: String?,
                              now: Date) -> [ExternalEvent] {
        let all = store.calendars(for: .event)
        let chosen = settings.importCalendarIDs.isEmpty
            ? all.filter { $0.calendarIdentifier != exportCalendarID }
            : all.filter { settings.importCalendarIDs.contains($0.calendarIdentifier) }
        let calendar = QuestDay.calendar
        let start = calendar.startOfDay(for: now)
        guard !chosen.isEmpty, let end = calendar.date(byAdding: .day, value: settings.horizonDays, to: start) else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: chosen)
        return store.events(matching: predicate).compactMap { event in
            let id = event.eventIdentifier ?? ""
            guard !own.contains(id), let begins = event.startDate, let ends = event.endDate else { return nil }
            return ExternalEvent(id: id + "@" + String(Int(begins.timeIntervalSince1970)), title: event.title ?? "Busy",
                                 start: begins, end: ends, allDay: event.isAllDay, calendarTitle: event.calendar?.title ?? "")
        }
    }

    private func reminders(in list: EKCalendar, book: QuestBook, links: [SyncLink],
                           settings: ExternalSyncSettings) async -> ReminderPlan {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        let incomplete: [ExternalReminder] = await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).map {
                    ExternalReminder(id: $0.calendarItemIdentifier, title: $0.title ?? "", completed: $0.isCompleted)
                })
            }
        }
        var known = Dictionary(incomplete.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for link in links where link.kind == .reminderCapture && known[link.externalID] == nil {
            if let reminder = store.calendarItem(withIdentifier: link.externalID) as? EKReminder {
                known[link.externalID] = ExternalReminder(id: link.externalID, title: reminder.title ?? "",
                                                          completed: reminder.isCompleted)
            }
        }
        let plan = SyncPlanner.reminders(Array(known.values), links: links, captures: book.lifeWorkspace.captures,
                                         completeHandled: settings.completeHandledReminders)
        for id in plan.completeReminders {
            if let reminder = store.calendarItem(withIdentifier: id) as? EKReminder {
                reminder.isCompleted = true
                try? store.save(reminder, commit: false)
            }
        }
        if !plan.completeReminders.isEmpty {
            do { try store.commit() } catch { store.reset() }
        }
        return plan
    }

    private func exportCalendar(_ id: String?) -> EKCalendar? {
        if let id, let calendar = store.calendar(withIdentifier: id), calendar.allowsContentModifications { return calendar }
        if let existing = store.calendars(for: .event).first(where: {
            $0.title == Self.calendarName && $0.allowsContentModifications
        }) {
            return existing
        }
        guard let source = store.defaultCalendarForNewEvents?.source
                ?? store.sources.first(where: { $0.sourceType == .local }) else { return nil }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = Self.calendarName
        calendar.source = source
        do {
            try store.saveCalendar(calendar, commit: true)
            return calendar
        } catch {
            return store.defaultCalendarForNewEvents
        }
    }
}
