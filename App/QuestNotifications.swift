import Foundation
import UserNotifications

@MainActor
enum QuestNotifications {
    private static let prefix = "quest-"
    private static let budget = 48

    static func sync(book: QuestBook, preferences: NotificationPreferences, requestPermission: Bool) async {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        if preferences.enabled && requestPermission && settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            settings = await center.notificationSettings()
        }
        guard !Task.isCancelled else { return }
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers:
            pending.filter { $0.identifier.hasPrefix(prefix) }.map(\.identifier)
        )
        guard preferences.enabled, settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let now = Date.now
        let calendar = QuestDay.calendar
        let reviews = preferences.reviews(after: now, calendar: calendar).map {
            Reminder(id: $0.id, title: $0.title, body: "Open SoloQuest to review your progress.", date: $0.date)
        }
        let questAlerts = reminders(book: book, preferences: preferences, now: now, calendar: calendar)
        let next = (reviews + questAlerts).sorted {
            $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date
        }
        for item in next.prefix(budget) {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: item.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }

    static func announce(previous: Profile, current: Profile) {
        let preferences = current.notificationPreferences
        guard preferences.allows(.now) else { return }
        let health = current.progression.health
        if preferences.health, current.survivalEnabled, health == 0, previous.progression.health > 0 {
            deliver(id: "health-weakened", title: "Your companion is resting",
                    body: "You can recover health when you’re ready.")
        }
        if preferences.achievements {
            let unlocked = current.game.achievements.filter {
                previous.game.unlocked[$0.id] == nil && current.game.unlocked[$0.id] != nil
            }
            if let first = unlocked.first {
                deliver(id: "achievement-" + first.id, title: "Achievement unlocked",
                        body: unlocked.count == 1 ? first.name : "\(unlocked.count) new achievements")
            }
        }
    }

    private static func deliver(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil),
                                               withCompletionHandler: nil)
    }

    private struct Reminder {
        var id: String
        var title: String
        var body: String
        var date: Date
    }

    private static func reminders(book: QuestBook, preferences: NotificationPreferences,
                                  now: Date, calendar: Calendar) -> [Reminder] {
        let today = QuestDay(now, calendar: calendar)
        var result: [Reminder] = []
        let reviewTime = QuestReminder(hour: preferences.reviewMinute / 60, minute: preferences.reviewMinute % 60)

        for quest in book.quests where !quest.paused {
            func append(_ date: Date, message: String) {
                guard date > now, preferences.allows(date, calendar: calendar) else { return }
                let id = prefix + quest.id.uuidString + "-" + String(Int(date.timeIntervalSince1970))
                let title = book.isPrivate(quest.id) ? "Private project task" : quest.title
                result.append(Reminder(id: id, title: title, body: message, date: date))
            }
            if preferences.streakNudges == true, quest.period == .daily, quest.recurrence != .once,
               quest.isScheduled(on: today, calendar: calendar),
               (book.record(for: quest, on: today)?.status ?? .open) == .open,
               let todayDate = today.date(in: calendar) {
                let streak = book.currentStreak(for: quest, through: today, calendar: calendar)
                let minute = preferences.streakNudgeMinute ?? 20 * 60
                if streak >= 3, let date = timestamp(on: todayDate, reminder: QuestReminder(hour: minute / 60, minute: minute % 60),
                                                    calendar: calendar) {
                    append(date, message: "Not done yet. Keep your \(streak)-day streak going.")
                }
            }
            if quest.period != .daily {
                guard let deadline = quest.deadline, let day = deadline.date(in: calendar),
                      book.record(for: quest, on: today)?.status != .complete else { continue }
                if preferences.deadlines, let reminder = quest.reminder,
                   let date = timestamp(on: day, reminder: reminder, calendar: calendar) {
                    append(date, message: "Task deadline today")
                }
                if preferences.upcoming, let before = calendar.date(byAdding: .day, value: -1, to: day),
                   let date = timestamp(on: before, reminder: reviewTime, calendar: calendar) {
                    append(date, message: "Task deadline tomorrow")
                }
                if preferences.overdue, let after = calendar.date(byAdding: .day, value: 1, to: day),
                   let date = timestamp(on: after, reminder: reviewTime, calendar: calendar) {
                    append(date, message: "Task deadline passed yesterday")
                }
                continue
            }

            let moved = quest.occurrenceMoves?.map(\.to).filter { $0 >= today }.min()
            let first = min(max(today, quest.start), moved ?? max(today, quest.start))
            guard preferences.dailyQuests, let reminder = quest.reminder,
                  let beginning = first.date(in: calendar) else { continue }
            let startCount = result.count
            for offset in 0..<370 {
                guard let date = calendar.date(byAdding: .day, value: offset, to: beginning) else { continue }
                let day = QuestDay(date, calendar: calendar)
                guard quest.isScheduled(on: day, calendar: calendar),
                      (book.record(for: quest, on: day)?.status ?? .open) == .open,
                      let time = timestamp(on: date, reminder: reminder, calendar: calendar) else { continue }
                append(time, message: "Daily task reminder")
                if result.count - startCount == budget { break }
            }
        }
        return result
    }

    private static func timestamp(on date: Date, reminder: QuestReminder, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: reminder.hour, minute: reminder.minute, second: 0, of: date)
    }
}
