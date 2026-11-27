import Foundation

struct RecurrenceOptions: Codable, Equatable {
    var end: QuestDay?
    var excluded: Set<QuestDay> = []
    var alternateWeekdays: Set<Int> = [2, 3, 4, 5, 6]
    var monthWeekday = 2
}

extension ScheduleRevision {
    func includes(_ day: QuestDay, calendar: Calendar) -> Bool {
        let options = options ?? RecurrenceOptions()
        guard !paused, start <= day, options.end.map({ day <= $0 }) ?? true,
              !options.excluded.contains(day) else { return false }
        switch recurrence {
        case .once: return start == day
        case .everyDay: return true
        case .interval:
            return start.distance(to: day, calendar: calendar)?.isMultiple(of: max(1, interval)) == true
        case .weekly, .biweekly, .intervalWeeks:
            let weeks = recurrence == .weekly ? 1 : recurrence == .biweekly ? 2 : max(1, interval)
            return start.distance(to: day, calendar: calendar)?.isMultiple(of: weeks * 7) == true
        default: break
        }
        guard let date = day.date(in: calendar) else { return false }
        let weekday = calendar.component(.weekday, from: date)
        switch recurrence {
        case .weekdays: return weekdays.contains(weekday)
        case .workdays: return (2...6).contains(weekday)
        case .weekends: return weekday == 1 || weekday == 7
        case .alternating:
            guard let anchor = start.date(in: calendar),
                  let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: anchor)?.start,
                  let thisWeek = calendar.dateInterval(of: .weekOfYear, for: date)?.start,
                  let elapsed = calendar.dateComponents([.day], from: startOfWeek, to: thisWeek).day else { return false }
            return (elapsed / 7).isMultiple(of: 2) ? weekdays.contains(weekday) : options.alternateWeekdays.contains(weekday)
        default: break
        }
        guard let days = calendar.range(of: .day, in: .month, for: date) else { return false }
        let last = days.count
        switch recurrence {
        case .monthly, .quarterly, .yearly, .intervalMonths:
            let months = (day.year - start.year) * 12 + day.month - start.month
            let step: Int
            switch recurrence {
            case .quarterly: step = 3
            case .yearly: step = 12
            case .intervalMonths: step = max(1, interval)
            default: step = 1
            }
            return months.isMultiple(of: step) && day.day == min(start.day, last)
        case .firstWeekday: return weekday == options.monthWeekday && day.day <= 7
        case .lastWeekday: return weekday == options.monthWeekday && day.day + 7 > last
        case .lastDay: return day.day == last
        default: return false
        }
    }
}

extension QuestBook {
    @discardableResult
    mutating func repeatTask(_ id: UUID, on destination: QuestDay, today: QuestDay = QuestDay(),
                             calendar: Calendar = QuestDay.calendar) throws -> UUID {
        guard let source = quests.first(where: { $0.id == id && $0.period == .daily }) else { throw QuestError.missing }
        guard destination > today else { throw QuestError.repeatDate }
        let origin = source.repeatOrigin ?? source.id
        if let scheduled = quests.first(where: {
            ($0.id == origin || $0.repeatOrigin == origin) && $0.isScheduled(on: destination, calendar: calendar)
        }) {
            return scheduled.id
        }
        var copy = source
        copy.id = UUID()
        copy.repeatOrigin = origin
        copy.occurrenceMoves = nil
        copy.routineID = nil
        copy.routineEntryID = nil
        copy.start = destination
        copy.recurrence = .once
        copy.paused = false
        copy.recurrenceOptions = nil
        try save(copy, today: today)
        return copy.id
    }
}
