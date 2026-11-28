import ActivityKit
import Foundation
import UserNotifications

@MainActor
enum StudyNotifications {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true
    }

    static func syncActivity(profile: Profile) async -> String? {
        await LiveFocus.sync(profile)
    }
}
