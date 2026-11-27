import Foundation

struct TaskTemplate: Codable, Equatable, Identifiable {
    var id = UUID()
    var task: Quest
    var source: UUID
}

struct RoutineEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var templateID: UUID
    var offset = 0
}

struct TaskRoutine: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var notes = ""
    var entries: [RoutineEntry] = []
    var archived = false
    var lifeProfileID: UUID?
}

struct PlanningLibrary: Codable, Equatable {
    var templates: [TaskTemplate] = []
    var routines: [TaskRoutine] = []
}

enum PlanningError: LocalizedError {
    case missing, title, selection, date, recurringConflict

    var errorDescription: String? {
        switch self {
        case .missing: "This saved task or routine is unavailable."
        case .title: "Enter a routine name."
        case .selection: "Choose at least one task."
        case .date: "Choose a date that is today or in the future."
        case .recurringConflict: "A task already has an active recurring series. Pause it before scheduling this routine automatically."
        }
    }
}

struct ScheduleCopyRow: Identifiable {
    let task: Quest
    let from: QuestDay
    let to: QuestDay
    let duplicate: Bool
    var id: String { task.id.uuidString + "/" + from.widgetKey + "/" + to.widgetKey }
}

extension QuestBook {
    var planningLibrary: PlanningLibrary { library ?? PlanningLibrary() }

    @discardableResult
    mutating func saveTemplate(for taskID: UUID) throws -> UUID {
        guard let task = quests.first(where: { $0.id == taskID && $0.period == .daily }) else {
            throw PlanningError.missing
        }
        return saveTemplate(from: task)
    }

    mutating func saveTemplate(from task: Quest) -> UUID {
        var library = planningLibrary
        let source = task.repeatOrigin ?? task.id
        let frozen = task.templateConfiguration
        if let existing = library.templates.first(where: { $0.source == source && $0.task == frozen }) {
            return existing.id
        }
        let template = TaskTemplate(task: frozen, source: source)
        library.templates.append(template)
        self.library = library
        return template.id
    }

    mutating func addTemplate(_ id: UUID, on day: QuestDay, today: QuestDay = QuestDay()) throws {
        guard day >= today else { throw PlanningError.date }
        guard let template = planningLibrary.templates.first(where: { $0.id == id }) else { throw PlanningError.missing }
        _ = try addCopy(of: template.task, source: template.source, to: day, today: today)
    }

    mutating func saveRoutine(_ input: TaskRoutine) throws {
        var routine = input
        routine.title = routine.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !routine.title.isEmpty else { throw PlanningError.title }
        var library = planningLibrary
        let known = Set(library.templates.map(\.id))
        guard !routine.entries.isEmpty else { throw PlanningError.selection }
        guard routine.entries.allSatisfy({ known.contains($0.templateID) && (0...6).contains($0.offset) }) else {
            throw PlanningError.missing
        }
        if let index = library.routines.firstIndex(where: { $0.id == routine.id }) {
            library.routines[index] = routine
        } else {
            library.routines.append(routine)
        }
        self.library = library
    }

    mutating func applyRoutine(_ id: UUID, on start: QuestDay, today: QuestDay = QuestDay(),
                               calendar: Calendar = QuestDay.calendar) throws {
        guard start >= today, let base = start.date(in: calendar) else { throw PlanningError.date }
        guard let routine = planningLibrary.routines.first(where: { $0.id == id && !$0.archived }) else {
            throw PlanningError.missing
        }
        var draft = self
        for entry in routine.entries {
            guard let date = calendar.date(byAdding: .day, value: entry.offset, to: base) else { throw PlanningError.date }
            guard let template = draft.planningLibrary.templates.first(where: { $0.id == entry.templateID }) else {
                throw PlanningError.missing
            }
            var task = template.task
            task.lifeProfileID = routine.lifeProfileID ?? task.lifeProfileID
            _ = try draft.addCopy(of: task, source: template.source, to: QuestDay(date, calendar: calendar),
                                  today: today, calendar: calendar)
        }
        self = draft
    }

    mutating func scheduleRoutine(_ id: UUID, on start: QuestDay, recurrence: Recurrence,
                                  today: QuestDay = QuestDay(), calendar: Calendar = QuestDay.calendar) throws {
        guard start >= today, let base = start.date(in: calendar) else { throw PlanningError.date }
        guard let routine = planningLibrary.routines.first(where: { $0.id == id && !$0.archived }) else {
            throw PlanningError.missing
        }
        let templates = Dictionary(uniqueKeysWithValues: planningLibrary.templates.map { ($0.id, $0) })
        var draft = self
        var activated = Set<UUID>()
        var occupied: [UUID: Set<Int>] = [:]
        for entry in routine.entries {
            guard let template = templates[entry.templateID], let date = calendar.date(byAdding: .day, value: entry.offset, to: base)
            else { throw PlanningError.missing }
            let position = recurrence == .weekly || recurrence == .biweekly ? entry.offset : 0
            guard occupied[template.source, default: []].insert(position).inserted else {
                throw PlanningError.recurringConflict
            }
            let duplicate = draft.quests.contains {
                $0.seriesSource == template.source && $0.routineID != id &&
                    $0.recurrence != .once && !$0.paused
            }
            let existing = draft.quests.first { $0.routineEntryID == entry.id }
            if let existing, !existing.paused, existing.recurrence == recurrence,
               existing.start == QuestDay(date, calendar: calendar) {
                activated.insert(existing.id)
                continue
            }
            guard !duplicate else { throw PlanningError.recurringConflict }
            var task = template.task.templateConfiguration
            task.id = existing?.id ?? UUID()
            task.repeatOrigin = template.source
            task.start = QuestDay(date, calendar: calendar)
            task.recurrence = recurrence
            task.lifeProfileID = routine.lifeProfileID ?? task.lifeProfileID
            task.routineID = id
            task.routineEntryID = entry.id
            try draft.save(task, today: today)
            activated.insert(task.id)
        }
        try draft.pauseRoutineTasks(id, except: activated, today: today)
        self = draft
    }

    mutating func pauseRoutineTasks(_ id: UUID, except keep: Set<UUID> = [], today: QuestDay = QuestDay()) throws {
        for task in quests.filter({ $0.routineID == id && !$0.paused && !keep.contains($0.id) }) {
            var paused = task
            paused.paused = true
            try save(paused, today: today)
        }
    }

    func previewCopy(from source: QuestDay, to target: QuestDay, days: Int,
                     calendar: Calendar = QuestDay.calendar) -> [ScheduleCopyRow] {
        guard let sourceDate = source.date(in: calendar), let targetDate = target.date(in: calendar) else { return [] }
        return (0..<min(7, max(0, days))).flatMap { offset -> [ScheduleCopyRow] in
            guard let from = calendar.date(byAdding: .day, value: offset, to: sourceDate),
                  let to = calendar.date(byAdding: .day, value: offset, to: targetDate) else { return [] }
            let a = QuestDay(from, calendar: calendar)
            let b = QuestDay(to, calendar: calendar)
            return quests.filter { $0.period == .daily && $0.isScheduled(on: a, calendar: calendar) }.map { task in
                ScheduleCopyRow(task: task, from: a, to: b, duplicate: hasOccurrence(task.seriesSource, on: b, calendar: calendar))
            }
        }
    }

    mutating func copySchedule(_ rows: [ScheduleCopyRow], today: QuestDay = QuestDay(),
                               calendar: Calendar = QuestDay.calendar) throws -> Int {
        guard rows.allSatisfy({ $0.to >= today }) else { throw PlanningError.date }
        var draft = self
        var inserted = 0
        for row in rows {
            guard let source = draft.quests.first(where: { $0.id == row.task.id && $0.isScheduled(on: row.from, calendar: calendar) })
            else { throw PlanningError.missing }
            if try draft.addCopy(of: source, source: source.seriesSource, to: row.to, today: today, calendar: calendar) {
                inserted += 1
            }
        }
        self = draft
        return inserted
    }

    mutating func saveSchedule(_ rows: [ScheduleCopyRow], start: QuestDay, name: String,
                               calendar: Calendar = QuestDay.calendar) throws {
        var draft = self
        let entries = rows.compactMap { row -> RoutineEntry? in
            guard let offset = start.distance(to: row.from, calendar: calendar), (0...6).contains(offset) else { return nil }
            return RoutineEntry(templateID: draft.saveTemplate(from: row.task), offset: offset)
        }
        try draft.saveRoutine(TaskRoutine(title: name, entries: entries, lifeProfileID: activeLifeProfile?.id))
        self = draft
    }

    private func hasOccurrence(_ source: UUID, on day: QuestDay, calendar: Calendar) -> Bool {
        quests.contains { $0.seriesSource == source && $0.isScheduled(on: day, calendar: calendar) }
    }

    private mutating func addCopy(of task: Quest, source: UUID, to day: QuestDay, today: QuestDay,
                                  calendar: Calendar = QuestDay.calendar) throws -> Bool {
        guard !hasOccurrence(source, on: day, calendar: calendar) else { return false }
        var copy = task.templateConfiguration
        copy.id = UUID()
        copy.repeatOrigin = source
        copy.start = day
        try save(copy, today: today)
        return true
    }
}

private extension Quest {
    var seriesSource: UUID { repeatOrigin ?? id }

    var templateConfiguration: Quest {
        var task = self
        task.recurrence = .once
        task.recurrenceOptions = nil
        task.scheduleHistory = []
        task.occurrenceMoves = nil
        task.paused = false
        task.routineID = nil
        task.routineEntryID = nil
        return task
    }
}
