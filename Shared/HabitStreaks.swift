import Foundation

enum HabitDay: Equatable {
    case done, missed, excused, pending, unscheduled
}

struct HabitStats: Equatable {
    var current: Int
    var best: Int
    var doneLast30: Int
    var scheduledLast30: Int
    var days: [QuestDay: HabitDay]
}

/// Streaks for repeating daily tasks. Done days extend a streak, excused days are neutral, and missed or
/// skipped days end it. Today never breaks a streak while it is still open.
extension QuestBook {
    private func statuses(for quest: Quest) -> [QuestDay: QuestStatus] {
        var result: [QuestDay: QuestStatus] = [:]
        for record in records where record.questID == quest.id {
            if let day = record.occurrence { result[day] = record.status }
        }
        return result
    }

    private func firstDay(of quest: Quest) -> QuestDay {
        quest.scheduleHistory.map(\.effective).min().map { min($0, quest.start) } ?? quest.start
    }

    private func classify(_ quest: Quest, on day: QuestDay, today: QuestDay, statuses: [QuestDay: QuestStatus],
                          calendar: Calendar) -> HabitDay {
        guard day <= today else { return .unscheduled }
        guard quest.isScheduled(on: day, calendar: calendar) else { return .unscheduled }
        switch statuses[day] {
        case .complete: return .done
        case .excused: return .excused
        case .skipped: return .missed
        default: return day == today ? .pending : .missed
        }
    }

    func currentStreak(for quest: Quest, through today: QuestDay, calendar: Calendar = QuestDay.calendar) -> Int {
        guard quest.period == .daily, quest.recurrence != .once else { return 0 }
        let statuses = statuses(for: quest)
        let first = firstDay(of: quest)
        var streak = 0
        var date = today.date(in: calendar)
        for _ in 0..<3_660 {
            guard let current = date else { break }
            let day = QuestDay(current, calendar: calendar)
            if day < first { break }
            switch classify(quest, on: day, today: today, statuses: statuses, calendar: calendar) {
            case .done: streak += 1
            case .missed: return streak
            case .excused, .pending, .unscheduled: break
            }
            date = calendar.date(byAdding: .day, value: -1, to: current)
        }
        return streak
    }

    /// Current and best streaks, the last 30 days' rate and each day's state for the last `window` days.
    func habitStats(for quest: Quest, through today: QuestDay, window: Int = 84,
                    calendar: Calendar = QuestDay.calendar) -> HabitStats {
        let statuses = statuses(for: quest)
        let first = firstDay(of: quest)
        var best = 0
        var run = 0
        var days: [QuestDay: HabitDay] = [:]
        var done30 = 0
        var scheduled30 = 0
        guard let end = today.date(in: calendar),
              let earliest = calendar.date(byAdding: .day, value: -730, to: end) else {
            return HabitStats(current: 0, best: 0, doneLast30: 0, scheduledLast30: 0, days: [:])
        }
        var date = max(earliest, first.date(in: calendar) ?? earliest)
        while date <= end {
            let day = QuestDay(date, calendar: calendar)
            let state = classify(quest, on: day, today: today, statuses: statuses, calendar: calendar)
            switch state {
            case .done:
                run += 1
                best = max(best, run)
            case .missed: run = 0
            case .excused, .pending, .unscheduled: break
            }
            let age = day.distance(to: today, calendar: calendar) ?? 0
            if age < window { days[day] = state }
            if age < 30 && (state == .done || state == .missed) {
                scheduled30 += 1
                if state == .done { done30 += 1 }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        return HabitStats(current: currentStreak(for: quest, through: today, calendar: calendar), best: best,
                          doneLast30: done30, scheduledLast30: scheduled30, days: days)
    }
}
