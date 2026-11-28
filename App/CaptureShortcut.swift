import AppIntents

struct CaptureSoloQuestItem: AppIntent {
    static let title: LocalizedStringResource = "Capture SoloQuest Item"
    static let description = IntentDescription("Save a task, idea or reminder to your SoloQuest inbox.")

    @Parameter(title: "Item") var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = ProfileStore.forApp()
        try store.update { try $0.questBook.capture(text) }
        return .result(dialog: "Saved to the SoloQuest inbox.")
    }
}

struct SoloQuestShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartStudySession(), phrases: [
            "Start studying in \(.applicationName)",
            "Start a study session in \(.applicationName)",
            "Start a focus session in \(.applicationName)"
        ], shortTitle: "Start studying", systemImageName: "timer")
        AppShortcut(intent: ToggleFocus(), phrases: [
            "Pause my \(.applicationName) timer",
            "Resume my \(.applicationName) timer"
        ], shortTitle: "Pause or resume focus", systemImageName: "pause.circle")
        AppShortcut(intent: CompleteTask(), phrases: [
            "Complete \(\.$task) in \(.applicationName)",
            "Mark \(\.$task) done in \(.applicationName)",
            "Complete a task in \(.applicationName)"
        ], shortTitle: "Complete a task", systemImageName: "checkmark.circle")
        AppShortcut(intent: TodaySummary(), phrases: [
            "What's left today in \(.applicationName)",
            "How's my day in \(.applicationName)"
        ], shortTitle: "What's left today", systemImageName: "list.bullet")
        AppShortcut(intent: CaptureSoloQuestItem(), phrases: [
            "Capture a task in \(.applicationName)",
            "Add to my \(.applicationName) inbox"
        ], shortTitle: "Quick capture", systemImageName: "tray")
    }
}
