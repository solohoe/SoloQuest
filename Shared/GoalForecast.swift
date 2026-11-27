import Foundation

struct GoalProgressChange: Codable, Equatable {
    var questID: UUID
    var day: QuestDay
    var delta: Decimal
}

enum GoalForecastStatus: String {
    case ahead = "Ahead of schedule"
    case onTrack = "On track"
    case slightlyBehind = "Slightly behind"
    case behind = "Behind schedule"
    case completed = "Completed"
    case moreData = "More progress data needed"
}

struct GoalForecast {
    let current: Decimal
    let remaining: Decimal
    let daysLeft: Int
    let requiredDaily: Decimal
    let recentDaily: Decimal?
    let estimatedDate: QuestDay?
    let status: GoalForecastStatus
}

extension QuestBook {
    func forecast(for goal: Quest, on today: QuestDay,
                  calendar: Calendar = QuestDay.calendar) -> GoalForecast? {
        guard goal.period != .daily, goal.measure.usesAmount, let due = goal.deadline,
              let days = today.distance(to: due, calendar: calendar),
              let todayDate = today.date(in: calendar),
              let weekStart = calendar.date(byAdding: .day, value: -6, to: todayDate) else { return nil }
        let start = max(QuestDay(weekStart, calendar: calendar), goal.start)
        let elapsed = max(1, (start.distance(to: today, calendar: calendar) ?? 0) + 1)
        let current = total(for: goal, on: today)
        let remaining = max(0, goal.target - current)
        let needed = remaining / Decimal(max(1, days))
        let inWindow: (QuestDay) -> Bool = { $0 >= start && $0 <= today }
        let manual = (goalProgressChanges ?? []).filter { $0.questID == goal.id && inWindow($0.day) }
        let study = (studyCredits ?? []).filter { $0.questID == goal.id && inWindow($0.day) }
        let linked = records.filter { record in
            record.status == .complete && record.parentID == goal.id &&
                record.completedAt.map { inWindow(record.occurrence ?? QuestDay($0, calendar: calendar)) } == true
        }
        let gain = manual.reduce(Decimal.zero) { $0 + $1.delta } +
            Decimal(study.reduce(0) { $0 + $1.seconds }) / 60 +
            linked.reduce(Decimal.zero) { $0 + $1.parentCredit }
        let pace: Decimal? = manual.isEmpty && study.isEmpty && linked.isEmpty ? nil : max(0, gain / Decimal(elapsed))
        var estimated: QuestDay?
        let status: GoalForecastStatus
        if remaining == 0 || record(for: goal, on: today)?.status == .complete {
            status = .completed
        } else if days < 0 {
            status = .behind
        } else if let pace {
            if pace > 0 {
                let offset = NSDecimalNumber(decimal: remaining / pace).doubleValue.rounded(.up)
                if offset.isFinite, (1...36_500).contains(offset),
                   let date = calendar.date(byAdding: .day, value: Int(offset), to: todayDate) {
                    estimated = QuestDay(date, calendar: calendar)
                }
            }
            if pace >= needed * Decimal(12) / 10 { status = .ahead }
            else if pace >= needed { status = .onTrack }
            else if pace >= needed * Decimal(8) / 10 { status = .slightlyBehind }
            else { status = .behind }
        } else {
            status = .moreData
        }
        return GoalForecast(current: current, remaining: remaining, daysLeft: days, requiredDaily: needed,
                            recentDaily: pace, estimatedDate: estimated, status: status)
    }
}
