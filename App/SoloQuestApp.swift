import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SoloQuestApp: App {
    @StateObject private var model = ProfileModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(Color(red: 0.27, green: 0.53, blue: 0.36))
        }
    }
}

@MainActor
final class ProfileModel: ObservableObject {
    @Published private(set) var profile = Profile()
    @Published var problem: String?
    @Published var activityMessage: String?

    private let store: ProfileStore
    private var reminderTask: Task<Void, Never>?

    init() {
        let files = FileManager.default
        let local = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SoloQuest", directoryHint: .isDirectory)
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            store = ProfileStore(folder: files.temporaryDirectory.appending(path: UUID().uuidString))
        } else {
            store = (try? ProfileStore.shared()) ?? ProfileStore(folder: local)
        }
        reload()
    }

    func reload() {
        do { profile = try store.read() }
        catch { problem = "SoloQuest could not read your profile." }
    }

    func saveProfile(name: String, survival: Bool) {
        update { profile in
            profile.progression.reconcile(profile.questBook)
            profile.characterName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            if profile.survivalEnabled != survival {
                profile.progression.healthStart = survival ? QuestDay() : nil
            }
            profile.survivalEnabled = survival
            profile.onboardingComplete = true
        }
    }

    func changeQuests(_ change: (inout QuestBook) throws -> Void, requestReminderPermission: Bool = false) -> Bool {
        do {
            profile = try store.update { profile in
                try change(&profile.questBook)
                profile.progression.reconcile(profile.questBook)
            }
            refreshQuestReminders(requestPermission: requestReminderPermission)
            return true
        } catch {
            problem = (error as? QuestError)?.errorDescription ?? "SoloQuest could not save your quests."
            return false
        }
    }

    func changeProgression(_ change: (inout Progression) throws -> Void) {
        do {
            profile = try store.update { profile in
                profile.progression.reconcile(profile.questBook)
                try change(&profile.progression)
            }
        } catch {
            problem = (error as? ProgressionError)?.errorDescription ?? "SoloQuest could not save progression."
        }
    }

    func reconcileProgression() {
        var next = profile.progression
        if profile.survivalEnabled && next.healthStart == nil { next.healthStart = QuestDay() }
        next.reconcile(profile.questBook)
        guard next != profile.progression else { return }
        changeProgression { progression in
            if profile.survivalEnabled && progression.healthStart == nil { progression.healthStart = QuestDay() }
        }
    }

    func refreshQuestReminders(requestPermission: Bool = false) {
        let prior = reminderTask
        if !requestPermission { prior?.cancel() }
        let book = profile.questBook
        reminderTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            await QuestNotifications.sync(book: book, requestPermission: requestPermission)
        }
    }

    func recordWin() {
        do {
            profile = try store.recordWin()
            WidgetCenter.shared.reloadTimelines(ofKind: "SoloQuestWins")
        } catch { problem = "SoloQuest could not record the win." }
    }

    func startFocus() {
        let now = Date.now
        var started: Date?
        update { profile in
            guard profile.activeFocus(at: now) == nil else { return }
            let deadline = now.addingTimeInterval(25 * 60)
            profile.focusEnd = deadline
            started = deadline
        }
        guard let deadline = started, profile.focusEnd == deadline else { return }
        activityMessage = nil
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            activityMessage = "Live Activities are unavailable on this device."
            return
        }
        do {
            _ = try Activity.request(
                attributes: FocusAttributes(),
                content: ActivityContent(state: .init(deadline: deadline), staleDate: deadline),
                pushType: nil
            )
        } catch { activityMessage = "The timer is running. The Live Activity could not start." }
    }

    func stopFocus() async {
        guard update({ $0.focusEnd = nil }) else { return }
        activityMessage = nil
        await endActivities(keeping: nil)
    }

    func reconcileFocus() async {
        let now = Date.now
        guard updateIfExpired(now) else { return }
        await endActivities(keeping: profile.activeFocus(at: now))
    }

    private func updateIfExpired(_ now: Date) -> Bool {
        guard let deadline = profile.focusEnd, deadline <= now else { return true }
        return update { current in
            if current.focusEnd == deadline { current.focusEnd = nil }
        }
    }

    private func endActivities(keeping deadline: Date?) async {
        for activity in Activity<FocusAttributes>.activities {
            if activity.content.state.deadline != deadline {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    @discardableResult
    private func update(_ change: (inout Profile) -> Void) -> Bool {
        do {
            profile = try store.update(change)
            return true
        } catch {
            problem = "SoloQuest could not save your changes."
            return false
        }
    }
}
