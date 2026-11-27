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
    private var studyTask: Task<Void, Never>?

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
            profile.progression.reconcile(profile.questBook, study: profile.study)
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
                profile.questBook.syncStudy(profile.study.sessions)
                profile.progression.reconcile(profile.questBook, study: profile.study)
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
                profile.progression.reconcile(profile.questBook, study: profile.study)
                try change(&profile.progression)
            }
        } catch {
            problem = (error as? ProgressionError)?.errorDescription ?? "SoloQuest could not save progression."
        }
    }

    func reconcileProgression() {
        var next = profile.progression
        if profile.survivalEnabled && next.healthStart == nil { next.healthStart = QuestDay() }
        next.reconcile(profile.questBook, study: profile.study)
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

    @discardableResult
    func changeStudy(_ change: (inout StudyBook) throws -> Void) -> Bool {
        do {
            profile = try store.update { profile in
                try change(&profile.study)
                profile.focusEnd = nil
                profile.questBook.syncStudy(profile.study.sessions)
                profile.progression.reconcile(profile.questBook, study: profile.study)
            }
            syncStudyPlatform()
            refreshQuestReminders()
            return true
        } catch {
            problem = (error as? StudyError)?.errorDescription ?? "SoloQuest could not save your study session."
            return false
        }
    }

    func reconcileFocus() {
        let now = Date.now
        if let deadline = profile.study.active?.deadline, deadline <= now {
            changeStudy { $0.settle(at: now) }
        } else {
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
        let book = profile.study
        studyTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            await StudyNotifications.sync(timer: book.active, enabled: book.settings.notifications)
            guard !Task.isCancelled else { return }
            let message = await StudyNotifications.syncActivity(timer: book.active)
            if !Task.isCancelled { activityMessage = message }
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
