import ActivityKit
import Foundation
import UserNotifications

@MainActor
enum StudyNotifications {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true
    }

    static func syncActivity(profile: Profile) async -> String? {
        let timer = profile.study.active
        let running = Activity<FocusAttributes>.activities
        for activity in running where timer == nil || activity.attributes.timerID != timer?.id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard !Task.isCancelled, let timer else { return nil }
        let state = FocusAttributes.ContentState(timer: timer, profile: profile)
        let content = ActivityContent(state: state, staleDate: state.deadline)
        if let activity = running.first(where: { $0.attributes.timerID == timer.id }) {
            if activity.content.state != state { await activity.update(content) }
            return nil
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        do {
            _ = try Activity.request(attributes: FocusAttributes(timerID: timer.id), content: content, pushType: nil)
            return nil
        } catch {
            return "The timer is saved. The Live Activity could not start."
        }
    }
}
