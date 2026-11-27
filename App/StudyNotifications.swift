import ActivityKit
import Foundation
import UserNotifications

@MainActor
enum StudyNotifications {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true
    }

    static func sync(timer: StudyTimer?, enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        let identifier = "study-phase"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard enabled, let timer, let deadline = timer.deadline,
              deadline > .now, !Task.isCancelled else { return }
        let content = UNMutableNotificationContent()
        content.title = timer.phase == .focus ? "Focus session complete" : "Break complete"
        content.body = "Open SoloQuest when you’re ready."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, deadline.timeIntervalSinceNow), repeats: false
        )
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func syncActivity(timer: StudyTimer?) async -> String? {
        let deadline = timer?.phase == .focus ? timer?.deadline : nil
        let running = Activity<FocusAttributes>.activities
        for activity in running where activity.content.state.deadline != deadline {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard !Task.isCancelled, timer?.phase == .focus, let deadline, deadline > .now,
              !running.contains(where: { $0.content.state.deadline == deadline }) else { return nil }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        do {
            _ = try Activity.request(attributes: FocusAttributes(),
                                     content: ActivityContent(state: .init(deadline: deadline), staleDate: deadline),
                                     pushType: nil)
            return nil
        } catch {
            return "The timer is running. The Live Activity could not start."
        }
    }
}
