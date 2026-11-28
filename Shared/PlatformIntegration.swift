import ActivityKit
import AppIntents
import Foundation
import UserNotifications
import WidgetKit

enum WidgetRefresh {
    static func quests() {
        for kind in ["SoloQuestCharacter", "SoloQuestProgress", "SoloQuestNextQuest", "SoloQuestChecklist", "SoloQuestToday"] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }
}

struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var deadline: Date?
        var stopwatchOrigin: Date?
        var frozenSeconds: Int?
        var heading: String?
        var details: String?
        var paused: Bool?
        var waiting: Bool?

        init(timer: StudyTimer, profile: Profile) {
            heading = timer.plan.mode == .pomodoro ? "Pomodoro · " + timer.phase.title : timer.plan.mode.title
            let subject = profile.study.subjects.first { $0.id == timer.plan.subjectID }?.name
            let skill = profile.progression.skills.first { (timer.plan.weights[$0.id] ?? 0) > 0 }?.name
            let task = timer.plan.taskFocus
            let privateProject = timer.plan.quests.contains { profile.questBook.isPrivate($0) } ||
                task?.privateOnSystemSurfaces == true || task.map { profile.questBook.isPrivate($0.taskID) } == true
            details = privateProject ? nil : [task?.title ?? subject, skill].compactMap { $0 }.joined(separator: " · ")
            deadline = timer.deadline
            paused = timer.isPaused
            waiting = timer.waiting
            if let running = timer.runningSince, timer.plan.mode == .stopwatch {
                stopwatchOrigin = running.addingTimeInterval(-timer.accumulated)
            }
            if deadline == nil && stopwatchOrigin == nil {
                let elapsed = timer.elapsed(at: .now)
                frozenSeconds = Int(timer.plan.limit(for: timer.phase).map { max(0, $0 - elapsed) } ?? elapsed)
            }
        }
    }

    var timerID: UUID?
}

enum StudyAlert {
    static func sync(timer: StudyTimer?, enabled: Bool, preferences: NotificationPreferences) async {
        let center = UNUserNotificationCenter.current()
        let identifier = "study-phase"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard enabled, let timer, let deadline = timer.deadline,
              deadline > .now, preferences.allows(deadline), !Task.isCancelled else { return }
        let content = UNMutableNotificationContent()
        content.title = timer.phase == .focus ? "Focus session complete" : "Break complete"
        content.body = "Open SoloQuest when you’re ready."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, deadline.timeIntervalSinceNow), repeats: false
        )
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}

struct RecordSmallWin: AppIntent {
    static let title: LocalizedStringResource = "Record a Small Win"
    static let description = IntentDescription("Add one to your SoloQuest small wins tally.")

    func perform() async throws -> some IntentResult {
        _ = try ProfileStore.shared().recordWin()
        WidgetCenter.shared.reloadTimelines(ofKind: "SoloQuestWins")
        return .result()
    }
}

struct CompleteWidgetQuest: AppIntent {
    static let title: LocalizedStringResource = "Complete Daily Task"
    static let isDiscoverable = false

    @Parameter(title: "Task ID") var questID: String
    @Parameter(title: "Scheduled day") var day: String

    init() {}

    init(questID: UUID, day: QuestDay) {
        self.questID = questID.uuidString
        self.day = day.widgetKey
    }

    func perform() async throws -> some IntentResult {
        defer { WidgetRefresh.quests() }
        guard let id = UUID(uuidString: questID),
              let store = try? ProfileStore.shared(),
              let profile = try? store.completeFromWidget(id, expectedDay: day) else { return .result() }
        let today = QuestDay()
        if day == today.widgetKey,
           let quest = profile.questBook.quests.first(where: { $0.id == id }),
           profile.questBook.record(for: quest, on: today)?.status == .complete {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            let prefix = "quest-" + id.uuidString + "-"
            let todays = pending.filter {
                guard $0.identifier.hasPrefix(prefix),
                      let when = ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() else { return false }
                return QuestDay(when) == today
            }
            center.removePendingNotificationRequests(withIdentifiers: todays.map(\.identifier))
        }
        return .result()
    }
}

extension Notification.Name {
    static let soloQuestStudyIntent = Self("SoloQuestStudyIntent")
}

struct ControlStudyActivity: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume Focus"
    static let isDiscoverable = false

    @Parameter(title: "Timer ID") var timerID: String
    @Parameter(title: "Resume") var resume: Bool

    init() {}

    init(timerID: UUID, resume: Bool) {
        self.timerID = timerID.uuidString
        self.resume = resume
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: timerID),
              let store = try? ProfileStore.shared(),
              let profile = try? store.controlStudyFromActivity(id, resume: resume) else { return .result() }
        await StudyAlert.sync(timer: profile.study.active, enabled: profile.study.settings.notifications,
                              preferences: profile.notificationPreferences)
        for activity in Activity<FocusAttributes>.activities where activity.attributes.timerID == id {
            if let current = profile.study.active, current.id == id {
                let state = FocusAttributes.ContentState(timer: current, profile: profile)
                await activity.update(ActivityContent(state: state, staleDate: state.deadline))
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        WidgetRefresh.quests()
        NotificationCenter.default.post(name: .soloQuestStudyIntent, object: nil)
        return .result()
    }
}
