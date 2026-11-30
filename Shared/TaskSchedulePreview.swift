import Foundation

extension Quest {
    /// Minutes needed each time for a time goal, or nil when the task has no time goal.
    var timeGoalMinutes: Int? {
        guard measure == .duration else { return nil }
        return max(1, NSDecimalNumber(decimal: target).intValue)
    }

    /// The first day on or after `day` when this task is due. Saved tasks follow their schedule history.
    /// Drafts in the editor pass `draft: true` to preview the settings that haven't been saved yet.
    func nextScheduledDay(from day: QuestDay, draft: Bool = false, within limit: Int = 400,
                          calendar: Calendar = QuestDay.calendar) -> QuestDay? {
        guard period == .daily, !paused, var date = max(day, start).date(in: calendar) else { return nil }
        let rule = revision(effective: min(start, day))
        for _ in 0..<limit {
            let candidate = QuestDay(date, calendar: calendar)
            let due = draft || scheduleHistory.isEmpty ? rule.includes(candidate, calendar: calendar)
                : isScheduled(on: candidate, calendar: calendar)
            if due { return candidate }
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
            date = next
        }
        return nil
    }
}

struct LaterTask: Identifiable {
    let task: Quest
    let next: QuestDay
    var id: UUID { task.id }
}

extension QuestBook {
    /// Daily tasks that aren't due today but come up later, such as weekday tasks on a weekend
    /// or one-time tasks set for a later date, with the day each is next due.
    func laterTasks(today: QuestDay, within days: Int = 60, calendar: Calendar = QuestDay.calendar) -> [LaterTask] {
        let limit = today.date(in: calendar).flatMap { calendar.date(byAdding: .day, value: days, to: $0) }.map { QuestDay($0, calendar: calendar) }
        return quests.compactMap { task -> LaterTask? in
            guard task.period == .daily, !task.paused, matchesLifeProfile(task.lifeProfileID),
                  !task.isScheduled(on: today, calendar: calendar),
                  let next = task.nextScheduledDay(from: today, calendar: calendar), next > today,
                  limit.map({ next <= $0 }) ?? true,
                  (record(for: task, on: next)?.status ?? .open) == .open else { return nil }
            return LaterTask(task: task, next: next)
        }.sorted { $0.next == $1.next ? $0.task.title < $1.task.title : $0.next < $1.next }
    }
}
