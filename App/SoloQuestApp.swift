import ActivityKit
import SwiftUI
import WidgetKit
import UserNotifications

@main
struct SoloQuestApp: App {
    @UIApplicationDelegateAdaptor(NotificationDelegate.self) private var notificationDelegate
    @StateObject private var model = ProfileModel()

    var body: some Scene {
        WindowGroup {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--character-gallery") {
                CharacterGallery()
            } else if arguments.contains("--creature-gallery") {
                CreatureGallery(mode: .pets)
            } else if arguments.contains("--boss-gallery") {
                CreatureGallery(mode: .bosses)
            } else if arguments.contains("--face-gallery") {
                CreatureGallery(mode: .faces)
            } else {
                RootView(model: model)
                    .tint(Color(red: 0.27, green: 0.53, blue: 0.36))
            }
        }
    }
}

final class NotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@MainActor
final class ProfileModel: ObservableObject {
    @Published private(set) var profile = Profile()
    @Published var problem: String?
    @Published var activityMessage: String?
    @Published var rewardToast: RewardToast?

    private let store: ProfileStore
    private var reminderTask: Task<Void, Never>?
    private var studyTask: Task<Void, Never>?

    init() {
        let files = FileManager.default
        let local = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SoloQuest", directoryHint: .isDirectory)
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            store = ProfileStore(folder: files.temporaryDirectory.appending(path: UUID().uuidString))
            if ProcessInfo.processInfo.arguments.contains("--ui-sample-data") {
                _ = try? store.update { $0 = SampleData.profile() }
            }
        } else if let shared = try? ProfileStore.shared() {
            // Earlier installs without shared storage saved here. Move that profile so widgets can see it.
            _ = try? shared.adopt(from: local)
            store = shared
        } else {
            store = ProfileStore(folder: local)
        }
        reload()
    }

    func reload() {
        do { profile = try store.read() }
        catch { problem = "SoloQuest could not read your profile." }
    }

    func saveProfile(name: String, survival: Bool) {
        update { profile in
            profile.reconcileGame()
            profile.characterName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            if profile.survivalEnabled != survival {
                profile.progression.healthStart = survival ? QuestDay() : nil
            }
            profile.survivalEnabled = survival
            profile.onboardingComplete = true
        }
    }

    func changeQuests(_ change: (inout QuestBook) throws -> Void, requestReminderPermission: Bool = false) -> Bool {
        let previous = profile
        do {
            profile = try store.update { profile in
                try change(&profile.questBook)
                profile.reconcileGame()
            }
            QuestNotifications.announce(previous: previous, current: profile)
            WidgetRefresh.quests()
            refreshQuestReminders(requestPermission: requestReminderPermission)
            noteRewards(since: previous)
            return true
        } catch {
            let explanation = (error as? LocalizedError)?.errorDescription
            problem = explanation ?? "SoloQuest could not save your tasks."
            return false
        }
    }

    @discardableResult
    func changeProgression(_ change: (inout Progression) throws -> Void) -> Bool {
        let previous = profile
        do {
            profile = try store.update { profile in
                profile.reconcileGame()
                try change(&profile.progression)
                profile.reconcileGame()
            }
            QuestNotifications.announce(previous: previous, current: profile)
            WidgetRefresh.quests()
            return true
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "SoloQuest could not save progression."
            return false
        }
    }

    func reconcileProgression() {
        var next = profile
        if next.survivalEnabled && next.progression.healthStart == nil { next.progression.healthStart = QuestDay() }
        next.progression.addStarterSkills()
        next.reconcileGame()
        guard next != profile else { return }
        changeGame { current in
            if current.survivalEnabled && current.progression.healthStart == nil {
                current.progression.healthStart = QuestDay()
            }
            current.progression.addStarterSkills()
        }
    }

    @discardableResult
    func changeGame(_ change: (inout Profile) throws -> Void) -> Bool {
        let previous = profile
        do {
            profile = try store.update { profile in
                profile.reconcileGame()
                try change(&profile)
                profile.reconcileGame()
            }
            QuestNotifications.announce(previous: previous, current: profile)
            WidgetRefresh.quests()
            return true
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "SoloQuest could not save your character changes."
            return false
        }
    }

    func refreshQuestReminders(requestPermission: Bool = false) {
        let prior = reminderTask
        if !requestPermission { prior?.cancel() }
        let book = profile.questBook
        let preferences = profile.notificationPreferences
        reminderTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            await QuestNotifications.sync(book: book, preferences: preferences, requestPermission: requestPermission)
        }
    }

    func exportBackup() -> Data? {
        do {
            return try ProfileBackup.encode(store.read())
        } catch {
            problem = (error as? BackupError)?.errorDescription ?? "The backup could not be created."
            return nil
        }
    }

    func restoreBackup(_ backup: ProfileBackup) -> Bool {
        do {
            profile = try store.replace(with: backup)
            rebuildSystemSurfaces()
            return true
        } catch {
            problem = "The backup could not be restored."
            return false
        }
    }

    func deleteAllData() -> Bool {
        do {
            profile = try store.clear()
            rebuildSystemSurfaces()
            return true
        } catch {
            problem = "SoloQuest could not delete its saved data."
            return false
        }
    }

    private func rebuildSystemSurfaces() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        refreshQuestReminders()
        syncStudyPlatform()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func recordWin() {
        do {
            profile = try store.recordWin()
            WidgetCenter.shared.reloadTimelines(ofKind: "SoloQuestWins")
        } catch { problem = "SoloQuest could not record the win." }
    }

    @discardableResult
    func changeStudy(_ change: (inout StudyBook) throws -> Void) -> Bool {
        updateFocusProfile { profile in
            try change(&profile.study)
            profile.focusEnd = nil
            profile.reconcileGame()
        }
    }

    func startTaskFocus(_ id: UUID, mode: StudyMode, minutes: Int, replacing current: UUID? = nil) -> Bool {
        updateFocusProfile { profile in
            let now = Date.now
            let plan = try profile.taskFocusPlan(for: id, mode: mode, minutes: minutes, at: now)
            if let current {
                guard profile.study.active?.plan.taskFocus?.taskID == current else { throw StudyError.active }
                profile.study.act(.stop, at: now)
            }
            try profile.study.start(plan, at: now)
            profile.focusEnd = nil
            profile.reconcileGame(now: now)
        }
    }

    func finishFocusedTask(_ id: UUID, on day: QuestDay) -> Bool {
        updateFocusProfile { try $0.completeFocusedTask(id, on: day) }
    }

    private func updateFocusProfile(_ change: (inout Profile) throws -> Void) -> Bool {
        let previous = profile
        do {
            profile = try store.update(change)
            syncStudyPlatform()
            QuestNotifications.announce(previous: previous, current: profile)
            WidgetRefresh.quests()
            refreshQuestReminders()
            noteRewards(since: previous)
            return true
        } catch {
            let explanation = (error as? LocalizedError)?.errorDescription
            problem = explanation ?? "SoloQuest could not save your focus session."
            return false
        }
    }

    /// Shows a brief, dismissible note when an action earned XP or gold. Losses never show a toast.
    private func noteRewards(since previous: Profile) {
        let xp = profile.progression.xp - previous.progression.xp
        let gold = profile.progression.gold - previous.progression.gold
        guard xp > 0 || gold > 0 else { return }
        rewardToast = RewardToast(xp: max(0, xp), gold: max(0, gold))
    }

    func reconcileFocus() {
        let now = Date.now
        if let deadline = profile.study.active?.deadline, deadline <= now {
            changeStudy { $0.settle(at: now) }
        } else {
            syncStudyPlatform()
        }
    }

    func saveNotificationPreferences(_ preferences: NotificationPreferences) {
        if update({ $0.notificationSettings = preferences }) {
            refreshQuestReminders(requestPermission: preferences.enabled)
            syncStudyPlatform()
        }
    }

    func setStudyNotifications(_ enabled: Bool) async {
        var allowed = false
        if enabled { allowed = await StudyNotifications.requestPermission() }
        changeStudy { $0.settings.notifications = allowed }
        if enabled && !allowed {
            problem = "Allow SoloQuest notifications in iPhone Settings to receive timer alerts."
        }
    }

    private func syncStudyPlatform() {
        let prior = studyTask
        prior?.cancel()
        let current = profile
        studyTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            await StudyAlert.sync(timer: current.study.active, enabled: current.study.settings.notifications,
                                  preferences: current.notificationPreferences)
            guard !Task.isCancelled else { return }
            let message = await StudyNotifications.syncActivity(profile: current)
            if !Task.isCancelled { activityMessage = message }
        }
    }

    @discardableResult
    private func update(_ change: (inout Profile) -> Void) -> Bool {
        do {
            profile = try store.update(change)
            WidgetRefresh.quests()
            return true
        } catch {
            problem = "SoloQuest could not save your changes."
            return false
        }
    }
}

struct RewardToast: Equatable, Identifiable {
    let id = UUID()
    let xp: Int
    let gold: Int
}
