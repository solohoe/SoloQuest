import Foundation

struct QuestDay: Codable, Hashable, Comparable {
    var year: Int
    var month: Int
    var day: Int

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    init(_ date: Date = .now, calendar: Calendar = Self.calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    func date(in calendar: Calendar = Self.calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    func distance(to other: Self, calendar: Calendar = Self.calendar) -> Int? {
        guard let start = date(in: calendar), let end = other.date(in: calendar) else { return nil }
        return calendar.dateComponents([.day], from: start, to: end).day
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

enum QuestPeriod: String, Codable, CaseIterable, Identifiable {
    case daily, weekly, monthly, yearly
    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// The last day of the current week, month or year, used as a goal's default deadline.
    func defaultDeadline(from date: Date = .now, calendar: Calendar = QuestDay.calendar) -> QuestDay? {
        let component: Calendar.Component
        switch self {
        case .daily: return nil
        case .weekly: component = .weekOfYear
        case .monthly: component = .month
        case .yearly: component = .year
        }
        guard let end = calendar.dateInterval(of: component, for: date)?.end,
              let last = calendar.date(byAdding: .day, value: -1, to: end) else { return nil }
        return QuestDay(last, calendar: calendar)
    }

    /// Shorter goals can count toward longer ones: daily into weekly or monthly, weekly into monthly, and anything into yearly.
    func canCount(toward parent: QuestPeriod) -> Bool {
        switch (self, parent) {
        case (.daily, .weekly), (.daily, .monthly), (.weekly, .monthly): true
        case (.yearly, _): false
        case (_, .yearly): true
        default: false
        }
    }
}

enum QuestMeasure: String, Codable, CaseIterable, Identifiable {
    case checklist, number, duration, distance, financial, cumulative, subtasks
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var usesAmount: Bool { self != .checklist && self != .subtasks }
}

enum QuestDifficulty: String, Codable, CaseIterable, Identifiable {
    case easy, medium, hard, elite
    var id: Self { self }
}

enum Recurrence: String, Codable, CaseIterable, Identifiable {
    case once, everyDay, workdays, weekends, weekdays, weekly, biweekly, monthly, quarterly, yearly
    case interval, intervalWeeks, intervalMonths, firstWeekday, lastWeekday, lastDay, alternating
    var id: Self { self }
    var title: String {
        switch self {
        case .once: "One time"
        case .everyDay: "Every day"
        case .workdays: "Every weekday"
        case .weekends: "Every weekend"
        case .weekly: "Every week"
        case .biweekly: "Every two weeks"
        case .monthly: "Every month"
        case .quarterly: "Every quarter"
        case .yearly: "Every year"
        case .intervalWeeks: "Every X weeks"
        case .intervalMonths: "Every X months"
        case .firstWeekday: "First specified weekday"
        case .lastWeekday: "Last specified weekday"
        case .lastDay: "Last day of the month"
        case .alternating: "Alternating workweeks"
        case .weekdays: "Selected weekdays"
        case .interval: "Every few days"
        }
    }
}

struct ScheduleRevision: Codable, Equatable {
    var effective: QuestDay
    var start: QuestDay
    var recurrence: Recurrence
    var weekdays: Set<Int>
    var interval: Int
    var paused: Bool
    var options: RecurrenceOptions?
}

struct QuestSubtask: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
}

struct QuestReminder: Codable, Equatable {
    var hour: Int
    var minute: Int
}

struct Quest: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var details = ""
    var notes = ""
    var category = ""
    var icon = "flag"
    var priority = false
    var priorityLevel: ProjectPriority?
    var urgentOverride: Bool?
    var importantOverride: Bool?
    var difficulty: QuestDifficulty = .medium
    var period: QuestPeriod = .daily
    var start = QuestDay()
    var deadline: QuestDay?
    var recurrence: Recurrence = .everyDay
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var interval = 2
    var reminder: QuestReminder?
    var paused = false
    var measure: QuestMeasure = .checklist
    var target = Decimal(1)
    var unit = ""
    var subtasks: [QuestSubtask] = []
    var parentID: UUID?
    var parentCredit = Decimal(1)
    var scheduleHistory: [ScheduleRevision] = []
    var skillWeights: [UUID: Int]?
    var customXP: Int?
    var customGold: Int?
    var healthReward: Int?
    var recurrenceOptions: RecurrenceOptions?
    var repeatOrigin: UUID?
    var lifeProfileID: UUID?
    var projectID: UUID?
    var projectColumnID: UUID?
    var prerequisiteIDs: Set<UUID>?
    var estimatedMinutes: Int?
    var routineID: UUID?
    var routineEntryID: UUID?
    var occurrenceMoves: [QuestMove]?
    var unfinishedPolicy: UnfinishedPolicy?
    /// Chosen to show on the Home Screen and Lock Screen widgets. When any task is chosen, widgets show only those.
    var showOnWidgets: Bool?
    /// Optional time of day in minutes after midnight, used for ordering Today and default reminders.
    var time: Int?

    func revision(effective day: QuestDay) -> ScheduleRevision {
        ScheduleRevision(effective: day, start: start, recurrence: recurrence,
                         weekdays: weekdays, interval: interval, paused: paused, options: recurrenceOptions)
    }

    func isScheduled(on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> Bool {
        guard period == .daily else { return !paused && start <= day }
        if let move = move(on: day) { return move.to == day }
        guard let schedule = scheduleHistory.last(where: { $0.effective <= day }) else { return false }
        return schedule.includes(day, calendar: calendar)
    }
}

enum QuestStatus: String, Codable, CaseIterable, Identifiable {
    case open, complete, skipped, excused
    var id: Self { self }
}

struct QuestRecord: Codable, Equatable, Identifiable {
    var id = UUID()
    var questID: UUID
    var occurrence: QuestDay?
    var title: String
    var status: QuestStatus = .open
    var amount = Decimal.zero
    var checked: Set<UUID> = []
    var updated: Date
    var completedAt: Date?
    var parentID: UUID?
    var parentCredit = Decimal.zero
    var completedByStudy: Bool?
}

enum QuestError: LocalizedError {
    case title, target, deadline, schedule, subtasks, parent, missing, inactive, incomplete, amount, finished, repeatDate, moveDate, moveConflict

    var errorDescription: String? {
        switch self {
        case .title: "Enter a task title."
        case .target: "Enter a target greater than zero."
        case .deadline: "Choose a deadline on or after the start date."
        case .schedule: "Choose at least one weekday or enter a valid repeat interval."
        case .subtasks: "Add at least one subtask."
        case .parent: "Choose a longer-term task with a numeric target."
        case .missing: "This task is no longer available."
        case .inactive: "This task is paused or unavailable today."
        case .incomplete: "Reach the target or check all subtasks first."
        case .amount: "Enter a valid nonnegative progress amount."
        case .moveDate: "Choose a different date. Continued work must move forward."
        case .moveConflict: "That date already has saved progress for this task. Choose another date."
        case .repeatDate: "Choose a future date for the fresh occurrence."
        case .finished: "Reopen the task before editing its progress."
        }
    }
}

struct QuestBook: Codable, Equatable {
    var quests: [Quest] = []
    var records: [QuestRecord] = []
    var events: [QuestRecord] = []
    var studyCredits: [StudyQuestCredit]?
    var defaultUnfinishedPolicy: UnfinishedPolicy?
    var unfinishedCheckedThrough: QuestDay?
    var library: PlanningLibrary?
    var workspace: LifeWorkspace?
    var dailyPlans: [DailyPlan]?
    var projects: [TaskProject]?
    var calendarBlocks: [TimeBlock]?
    var priorityPreferences: PriorityPreferences?
    var goalProgressChanges: [GoalProgressChange]?
    var searchPresets: [SearchPreset]?
    var externalSync: ExternalSyncState?
    /// The first day of the most recently planned week.
    var plannedWeek: QuestDay?
    /// Habit days excused with a rest day, as task ID and day keys.
    var protectedDays: [String]?
    /// Tasks the user deleted. Kept out of every list, but their history keeps earned rewards valid.
    var deletedTasks: [Quest]?
    /// Daily task IDs in the order you arranged them by hand, used by Home and the widgets. Nil means automatic order.
    var taskOrder: [UUID]?
    /// Today's tasks you chose to continue tomorrow if unfinished. They stay on their day until the day ends.
    var carryRequests: [QuestCarry]?

    mutating func save(_ input: Quest, today: QuestDay = QuestDay()) throws {
        var quest = input
        if let prior = quests.first(where: { $0.id == quest.id }) { quest.period = prior.period }
        quest.title = quest.title.trimmingCharacters(in: .whitespacesAndNewlines)
        quest.subtasks = quest.subtasks.compactMap { task in
            var task = task
            task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return task.title.isEmpty ? nil : task
        }
        guard !quest.title.isEmpty else { throw QuestError.title }
        try validateDependencies(quest)
        if let column = quest.projectColumnID, project(for: quest)?.columns.contains(where: { $0.id == column }) != true {
            quest.projectColumnID = nil
        }
        if let estimate = quest.estimatedMinutes { quest.estimatedMinutes = min(1_000_000, max(0, estimate)) }
        if quest.period != .daily {
            guard let due = quest.deadline, due >= quest.start else { throw QuestError.deadline }
        }
        if quest.measure.usesAmount, quest.target.isNaN || quest.target <= 0 || quest.target > 1_000_000_000_000 {
            throw QuestError.target
        }
        if quest.measure == .subtasks, quest.subtasks.isEmpty { throw QuestError.subtasks }
        if quest.period == .daily {
            let options = quest.recurrenceOptions ?? RecurrenceOptions()
            let validInterval = !(quest.recurrence == .interval || quest.recurrence == .intervalWeeks ||
                                  quest.recurrence == .intervalMonths) || (1...365).contains(quest.interval)
            let validDays = quest.recurrence != .weekdays || !quest.weekdays.isEmpty
            let validAlternate = quest.recurrence != .alternating || !quest.weekdays.isEmpty || !options.alternateWeekdays.isEmpty
            guard validInterval, validDays, validAlternate, (1...7).contains(options.monthWeekday),
                  options.end.map({ $0 >= quest.start }) ?? true else { throw QuestError.schedule }
        }
        if let weights = quest.skillWeights, !weights.isEmpty {
            guard weights.values.allSatisfy({ (1...100).contains($0) }),
                  weights.values.reduce(0, +) == 100 else { throw ProgressionError.weights }
        }
        if let parentID = quest.parentID {
            guard let parent = quests.first(where: { $0.id == parentID }),
                  canLink(quest.period, to: parent), !quest.parentCredit.isNaN,
                  quest.parentCredit > 0, quest.parentCredit <= 1_000_000_000_000 else {
                throw QuestError.parent
            }
        }

        if let index = quests.firstIndex(where: { $0.id == quest.id }) {
            let prior = quests[index]
            if !quest.measure.usesAmount, quests.contains(where: { $0.parentID == quest.id }) {
                throw QuestError.parent
            }
            quest.period = prior.period
            quest.scheduleHistory = prior.scheduleHistory
            quest.occurrenceMoves = prior.occurrenceMoves
            let revision = quest.revision(effective: today)
            if prior.revision(effective: today) != revision {
                quest.scheduleHistory.removeAll { $0.effective == today }
                quest.scheduleHistory.append(revision)
                quest.scheduleHistory.sort { $0.effective < $1.effective }
            }
            quests[index] = quest
        } else {
            quest.scheduleHistory = [quest.revision(effective: today)]
            quests.append(quest)
        }
    }

    func canLink(_ child: QuestPeriod, to parent: Quest) -> Bool {
        parent.measure.usesAmount && child.canCount(toward: parent.period)
    }

    func visible(_ period: QuestPeriod, today: QuestDay) -> [Quest] {
        quests.filter { $0.period == period && (period != .daily || $0.isScheduled(on: today)) }
    }

    func record(for quest: Quest, on day: QuestDay) -> QuestRecord? {
        records.first { $0.questID == quest.id && $0.occurrence == (quest.period == .daily ? day : nil) }
    }

    func total(for quest: Quest, on day: QuestDay) -> Decimal {
        let manual = record(for: quest, on: day)?.amount ?? 0
        let occurrence = quest.period == .daily ? day : nil
        let seconds = (studyCredits ?? []).reduce(0) { total, credit in
            credit.questID == quest.id && credit.occurrence == occurrence ? total + credit.seconds : total
        }
        return records.reduce(manual + Decimal(seconds) / 60) { total, record in
            record.status == .complete && record.parentID == quest.id ? total + record.parentCredit : total
        }
    }

    func ready(_ quest: Quest, on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> Bool {
        guard unmetPrerequisites(quest, on: day, calendar: calendar).isEmpty else { return false }
        let record = record(for: quest, on: day)
        switch quest.measure {
        case .checklist: return true
        case .subtasks: return quest.subtasks.allSatisfy { record?.checked.contains($0.id) == true }
        default: return total(for: quest, on: day) >= quest.target
        }
    }

    mutating func setStatus(_ status: QuestStatus, for id: UUID, at now: Date = .now,
                            calendar: Calendar = QuestDay.calendar, dayOverride: QuestDay? = nil,
                            study: Bool = false) throws {
        let day = dayOverride ?? QuestDay(now, calendar: calendar)
        let quest: Quest
        if study && status == .open, let existing = quests.first(where: { $0.id == id }) {
            quest = existing
        } else {
            quest = try activeQuest(id, day: day, calendar: calendar)
        }
        var item = record(for: quest, on: day) ?? newRecord(quest, day: day, now: now)
        guard item.status != status else { return }
        if status == .complete {
            guard unmetPrerequisites(quest, on: day, calendar: calendar).isEmpty else { throw ProjectError.blocked }
            guard ready(quest, on: day, calendar: calendar) else { throw QuestError.incomplete }
        }
        let previousParent = item.parentID
        item.status = status
        item.completedByStudy = study && status == .complete ? true : nil
        item.completedAt = status == .complete ? now : nil
        item.parentID = status == .complete ? quest.parentID : nil
        item.parentCredit = status == .complete ? quest.parentCredit : 0
        item.title = quest.title
        store(item, at: now)
        log(item, at: now)
        reconcileParent(previousParent, day: day, now: now)
    }

    mutating func setAmount(_ amount: Decimal, for id: UUID, at now: Date = .now,
                            calendar: Calendar = QuestDay.calendar) throws {
        guard !amount.isNaN, amount >= 0, amount <= 1_000_000_000_000 else { throw QuestError.amount }
        let day = QuestDay(now, calendar: calendar)
        let quest = try activeQuest(id, day: day, calendar: calendar)
        guard quest.measure.usesAmount else { throw QuestError.amount }
        var item = record(for: quest, on: day) ?? newRecord(quest, day: day, now: now)
        guard item.status == .open else { throw QuestError.finished }
        if quest.period != .daily && item.amount != amount {
            let delta = amount - item.amount
            goalProgressChanges = (goalProgressChanges ?? []) + [GoalProgressChange(questID: id, day: day, delta: delta)]
        }
        item.amount = amount
        store(item, at: now)
    }

    mutating func toggle(_ subtaskID: UUID, for id: UUID, at now: Date = .now,
                         calendar: Calendar = QuestDay.calendar, dayOverride: QuestDay? = nil) throws {
        let day = dayOverride ?? QuestDay(now, calendar: calendar)
        let quest = try activeQuest(id, day: day, calendar: calendar)
        guard quest.subtasks.contains(where: { $0.id == subtaskID }) else { throw QuestError.missing }
        var item = record(for: quest, on: day) ?? newRecord(quest, day: day, now: now)
        guard item.status == .open else { throw QuestError.finished }
        if item.checked.remove(subtaskID) == nil { item.checked.insert(subtaskID) }
        store(item, at: now)
    }

    mutating func reorder(_ ids: [UUID]) {
        let selected = Set(ids)
        let existing = quests.filter { selected.contains($0.id) }
        guard existing.count == ids.count else { return }
        let byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        var ordered = ids.compactMap { byID[$0] }.makeIterator()
        for index in quests.indices where selected.contains(quests[index].id) {
            if let quest = ordered.next() { quests[index] = quest }
        }
    }

    private mutating func log(_ item: QuestRecord, at now: Date) {
        var event = item
        event.id = UUID()
        event.updated = now
        events.append(event)
    }

    private mutating func reconcileParent(_ id: UUID?, day: QuestDay, now: Date) {
        guard let id, let quest = quests.first(where: { $0.id == id }),
              var item = record(for: quest, on: day), item.status == .complete,
              !ready(quest, on: day) else { return }
        let next = item.parentID
        item.status = .open
        item.completedByStudy = nil
        item.completedAt = nil
        item.parentID = nil
        item.parentCredit = 0
        store(item, at: now)
        log(item, at: now)
        reconcileParent(next, day: day, now: now)
    }

    private func activeQuest(_ id: UUID, day: QuestDay, calendar: Calendar) throws -> Quest {
        guard let quest = quests.first(where: { $0.id == id }) else { throw QuestError.missing }
        guard quest.isScheduled(on: day, calendar: calendar) else { throw QuestError.inactive }
        return quest
    }

    private func newRecord(_ quest: Quest, day: QuestDay, now: Date) -> QuestRecord {
        QuestRecord(questID: quest.id, occurrence: quest.period == .daily ? day : nil,
                    title: quest.title, updated: now)
    }

    private mutating func store(_ item: QuestRecord, at now: Date) {
        var item = item
        item.updated = now
        if let index = records.firstIndex(where: { $0.id == item.id }) {
            records[index] = item
        } else {
            records.append(item)
        }
    }
}
