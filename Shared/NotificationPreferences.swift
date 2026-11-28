import Foundation

struct NotificationPreferences: Codable, Equatable {
    var enabled = true
    var dailyQuests = true
    var deadlines = true
    var upcoming = false
    var overdue = false
    var dailyReview = false
    var weeklyReview = false
    var monthlyReview = false
    var health = false
    var achievements = false
    var quiet = false
    var quietStart = 22 * 60
    var quietEnd = 8 * 60
    var reviewMinute = 18 * 60
    /// Optional evening reminder for habits whose streak is at risk.
    var streakNudges: Bool?
    var streakNudgeMinute: Int?

    func allows(_ date: Date, calendar: Calendar = QuestDay.calendar) -> Bool {
        guard enabled else { return false }
        guard quiet && quietStart != quietEnd else { return true }
        let time = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if quietStart < quietEnd { return time < quietStart || time >= quietEnd }
        return time >= quietEnd && time < quietStart
    }
}

struct ScheduledReview {
    var id: String
    var title: String
    var date: Date
}

extension NotificationPreferences {
    func reviews(after now: Date, calendar: Calendar = QuestDay.calendar) -> [ScheduledReview] {
        let today = calendar.startOfDay(for: now)
        let firstWeekday = calendar.firstWeekday
        var result: [ScheduledReview] = []
        for index in 0..<32 {
            guard let day = calendar.date(byAdding: .day, value: index, to: today),
                  let time = calendar.date(bySettingHour: reviewMinute / 60, minute: reviewMinute % 60, second: 0, of: day),
                  time > now, allows(time, calendar: calendar) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let weekEnds = weekday == (firstWeekday + 5) % 7 + 1
            let monthEnds = calendar.date(byAdding: .day, value: 1, to: day)
                .map { calendar.component(.month, from: $0) != calendar.component(.month, from: day) } ?? false
            let title: String
            if monthlyReview && monthEnds { title = "Monthly review" }
            else if weeklyReview && weekEnds { title = "Weekly review" }
            else if dailyReview && index < 7 { title = "End-of-day review" }
            else { continue }
            result.append(ScheduledReview(id: "quest-review-\(QuestDay(day, calendar: calendar).widgetKey)",
                                          title: title, date: time))
        }
        return result
    }
}
