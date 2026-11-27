import Foundation

struct DailyPlan: Codable, Equatable {
    var day: QuestDay
    var lifeProfileID: UUID?
    var priorities: [UUID] = []
    var reflection = ""
}

enum ReviewDecision: Equatable {
    case tomorrow, nextScheduled, repeatScheduled, reschedule(QuestDay), excuse
}

enum DailyPlanningError: LocalizedError {
    case priorities, date, changed
    var errorDescription: String? {
        switch self {
        case .priorities: "Choose up to three priorities for this day."
        case .date: "There is no later scheduled date for one of these tasks."
        case .changed: "One of the selected tasks changed. Refresh the review and try again."
        }
    }
}

extension QuestBook {
    func plan(for day: QuestDay) -> DailyPlan {
        let scope = activeLifeProfile?.id
        return dailyPlans?.first { $0.day == day && $0.lifeProfileID == scope }
            ?? DailyPlan(day: day, lifeProfileID: scope)
    }

    func reviewTasks(on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> [Quest] {
        quests.filter { $0.period == .daily && matchesLifeProfile($0.lifeProfileID) &&
            $0.wasPlanned(on: day, calendar: calendar) }
    }

    mutating func togglePriority(_ id: UUID, on day: QuestDay) throws {
        guard reviewTasks(on: day).contains(where: { $0.id == id }) else { throw DailyPlanningError.changed }
        var plan = plan(for: day)
        if plan.priorities.contains(id) {
            plan.priorities.removeAll { $0 == id }
        } else {
            guard plan.priorities.count < 3 else { throw DailyPlanningError.priorities }
            plan.priorities.append(id)
        }
        savePlan(plan)
    }

    mutating func saveReflection(_ text: String, on day: QuestDay) {
        var plan = plan(for: day)
        plan.reflection = String(text.prefix(8_000))
        savePlan(plan)
    }

    private mutating func savePlan(_ plan: DailyPlan) {
        var plans = dailyPlans ?? []
        if let index = plans.firstIndex(where: { $0.day == plan.day && $0.lifeProfileID == plan.lifeProfileID }) {
            plans[index] = plan
        } else {
            plans.append(plan)
        }
        dailyPlans = plans
    }

    mutating func applyReview(_ decision: ReviewDecision, to ids: Set<UUID>, on source: QuestDay,
                              now: Date = .now, calendar: Calendar = QuestDay.calendar) throws {
        let today = QuestDay(now, calendar: calendar)
        guard source <= today, let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else {
            throw DailyPlanningError.date
        }
        let next = QuestDay(tomorrow, calendar: calendar)
        var draft = self
        let tasks = reviewTasks(on: source, calendar: calendar).filter { ids.contains($0.id) }
        guard tasks.count == ids.count else { throw DailyPlanningError.changed }
        for task in tasks {
            guard task.isScheduled(on: source, calendar: calendar),
                  (draft.record(for: task, on: source)?.status ?? .open) == .open else {
                throw DailyPlanningError.changed
            }
            switch decision {
            case .tomorrow:
                try draft.moveTask(task.id, from: source, to: next, reason: .continueWork, at: now, calendar: calendar)
            case .nextScheduled:
                guard let date = draft.nextAvailable(for: task, from: next, calendar: calendar) else {
                    throw DailyPlanningError.date
                }
                try draft.moveTask(task.id, from: source, to: date, reason: .continueWork, at: now, calendar: calendar)
            case .repeatScheduled:
                guard let date = task.nextScheduledDay(from: tomorrow, calendar: calendar) else {
                    throw DailyPlanningError.date
                }
                _ = try draft.repeatTask(task.id, on: date, today: today, calendar: calendar)
            case .reschedule(let date):
                try draft.moveTask(task.id, from: source, to: date, reason: .reschedule, at: now, calendar: calendar)
            case .excuse:
                try draft.setStatus(.excused, for: task.id, at: now, calendar: calendar, dayOverride: source)
            }
        }
        self = draft
    }
}

extension Quest {
    var recurrenceHorizon: Int {
        switch recurrence {
        case .intervalMonths: max(366, interval * 31)
        case .intervalWeeks: max(366, interval * 7)
        default: 366
        }
    }

    func nextScheduledDay(from first: Date, calendar: Calendar) -> QuestDay? {
        (0...recurrenceHorizon).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
            .map { QuestDay($0, calendar: calendar) }
            .first { isScheduled(on: $0, calendar: calendar) }
    }
}

struct ReviewTotals: Equatable {
    var xp = 0
    var gold = 0
    var skillLevels = 0
    var studySeconds = 0
    var focusSeconds = 0
}

extension Profile {
    func reviewTotals(on day: QuestDay) -> ReviewTotals {
        var totals = ReviewTotals()
        var before: [UUID: Int] = [:]
        var onDay: [UUID: Int] = [:]
        for grant in progression.ledger where grant.active && grant.day <= day {
            if grant.day == day {
                totals.xp += grant.reward.xp
                totals.gold += grant.reward.gold
                for (skill, xp) in grant.skillXP { onDay[skill, default: 0] += xp }
            } else {
                for (skill, xp) in grant.skillXP { before[skill, default: 0] += xp }
            }
        }
        let scale = progression.settings.curveScale
        totals.skillLevels = onDay.reduce(0) { levels, item in
            let start = before[item.key, default: 0]
            return levels + LevelCurve.level(for: start + item.value, scale: scale) - LevelCurve.level(for: start, scale: scale)
        }
        let sessions = study.sessions.filter { $0.day == day }
        totals.focusSeconds = sessions.reduce(0) { $0 + $1.seconds }
        totals.studySeconds = sessions.filter { $0.taskFocus == nil }.reduce(0) { $0 + $1.seconds }
        return totals
    }
}
