import Foundation
import UserNotifications

@MainActor
enum QuestNotifications {
    private static let prefix = "quest-"
    private static let budget = 48

    static func sync(book: QuestBook, requestPermission: Bool) async {
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        if requestPermission && settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            settings = await center.notificationSettings()
        }
        guard !Task.isCancelled else { return }
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers:
            pending.filter { $0.identifier.hasPrefix(prefix) }.map(\.identifier)
        )
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let now = Date.now
        let calendar = QuestDay.calendar
        let next = reminders(book: book, now: now, calendar: calendar)
        for (quest, time) in next.prefix(budget) {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            content.title = quest.title
            content.body = quest.period == .daily ? "Daily quest reminder" : "Quest deadline today"
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: time)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let id = prefix + quest.id.uuidString + "-" + String(Int(time.timeIntervalSince1970))
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    private static func reminders(book: QuestBook, now: Date, calendar: Calendar) -> [(Quest, Date)] {
        let today = QuestDay(now, calendar: calendar)
        var result: [(Quest, Date)] = []
        for quest in book.quests {
            guard let reminder = quest.reminder, !quest.paused else { continue }
            if quest.period != .daily {
                guard let deadline = quest.deadline,
                      book.record(for: quest, on: today)?.status != .complete,
                      let date = timestamp(for: deadline, reminder: reminder, calendar: calendar),
                      date > now else { continue }
                result.append((quest, date))
                continue
            }

            let first = max(today, quest.start)
            guard let beginning = first.date(in: calendar) else { continue }
            var count = 0
            for offset in 0..<370 {
                guard let date = calendar.date(byAdding: .day, value: offset, to: beginning) else { continue }
                let day = QuestDay(date, calendar: calendar)
                guard quest.isScheduled(on: day, calendar: calendar),
                      (book.record(for: quest, on: day)?.status ?? .open) == .open,
                      let time = timestamp(for: day, reminder: reminder, calendar: calendar),
                      time > now else { continue }
                result.append((quest, time))
                count += 1
                if count == budget { break }
            }
        }
        return result.sorted { $0.1 < $1.1 }
    }

    private static func timestamp(for day: QuestDay, reminder: QuestReminder, calendar: Calendar) -> Date? {
        guard let date = day.date(in: calendar) else { return nil }
        return calendar.date(bySettingHour: reminder.hour, minute: reminder.minute, second: 0, of: date)
    }
}
