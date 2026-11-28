import ActivityKit
import AppIntents
import Foundation
import WidgetKit

extension ProfileStore {
    /// The store the app uses: shared storage when the App Group is available, otherwise the app's own folder.
    /// Actions that run inside the app use this so they also work on installs without shared storage.
    static func forApp() -> ProfileStore {
        if let shared = try? shared() { return shared }
        let local = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SoloQuest", directoryHint: .isDirectory)
        return ProfileStore(folder: local)
    }
}

extension Profile {
    /// A study plan that reuses the subject and skill split of the latest timed study session.
    func quickStudyPlan(minutes: Int, mode: StudyMode) -> StudyPlan {
        var plan = StudyPlan()
        plan.mode = mode
        plan.minutes = min(1_440, max(1, minutes))
        if let last = study.sessions.last(where: { !$0.manual && $0.taskFocus == nil }) {
            plan.weights = last.weights
            plan.subjectID = study.subjects.contains { $0.id == last.subjectID } ? last.subjectID : nil
        }
        return plan
    }

    /// Starts a session unless one is already running. Returns whether a new session started.
    @discardableResult
    mutating func startQuickStudy(minutes: Int, mode: StudyMode, at now: Date = .now) throws -> Bool {
        guard study.active == nil else { return false }
        try study.start(quickStudyPlan(minutes: minutes, mode: mode), at: now)
        focusEnd = nil
        reconcileGame(now: now)
        return true
    }

    /// One button for Control Center: start a 25-minute session, or pause, resume or begin the next phase.
    mutating func toggleFocus(at now: Date = .now) throws -> String {
        defer { reconcileGame(now: now) }
        guard let timer = study.active else {
            try startQuickStudy(minutes: 25, mode: .countdown, at: now)
            return "Started a 25-minute focus session."
        }
        if timer.waiting {
            study.act(.advance, at: now)
            return "Started the next phase."
        }
        if timer.isPaused {
            study.act(.resume, at: now)
            return "Resumed focus."
        }
        study.act(.pause, at: now)
        return "Paused focus."
    }
}

/// Starts, updates or ends the focus Live Activity so it matches the saved timer.
enum LiveFocus {
    static func sync(_ profile: Profile) async -> String? {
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

    static func refresh(_ profile: Profile) async {
        _ = await sync(profile)
        await StudyAlert.sync(timer: profile.study.active, enabled: profile.study.settings.notifications,
                              preferences: profile.notificationPreferences)
        WidgetRefresh.quests()
        NotificationCenter.default.post(name: .soloQuestStudyIntent, object: nil)
    }
}

enum StudyModeChoice: String, AppEnum {
    case timer, stopwatch, pomodoro

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Study mode"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .timer: "Timer", .stopwatch: "Stopwatch", .pomodoro: "Pomodoro"
    ]

    var mode: StudyMode {
        switch self {
        case .timer: .countdown
        case .stopwatch: .stopwatch
        case .pomodoro: .pomodoro
        }
    }
}

/// Runs inside the app, so it works without shared storage and can start the Live Activity.
struct StartStudySession: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start Study Session"
    static let description = IntentDescription("Start a SoloQuest focus timer with your usual subject and skills.")

    @Parameter(title: "Minutes", default: 25, inclusiveRange: (1, 600)) var minutes: Int
    @Parameter(title: "Mode", default: .timer) var mode: StudyModeChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Start a \(\.$minutes)-minute \(\.$mode) session")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var started = false
        let profile = try ProfileStore.forApp().update { started = try $0.startQuickStudy(minutes: minutes, mode: mode.mode) }
        await LiveFocus.refresh(profile)
        guard started else { return .result(dialog: "A study session is already running.") }
        let reply = mode == .stopwatch ? "Stopwatch started. Good luck!" : "Started a \(minutes)-minute session. Good luck!"
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

/// The Control Center button: start a session, or pause and resume the current one.
struct ToggleFocus: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start or Pause Focus"
    static let description = IntentDescription("Starts a 25-minute focus session, or pauses and resumes the current one.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var message = ""
        let profile = try ProfileStore.forApp().update { message = try $0.toggleFocus() }
        await LiveFocus.refresh(profile)
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}
