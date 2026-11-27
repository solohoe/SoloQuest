import AppIntents

struct CaptureSoloQuestItem: AppIntent {
    static let title: LocalizedStringResource = "Capture SoloQuest Item"
    static let description = IntentDescription("Save a task, idea or reminder to your SoloQuest inbox.")

    @Parameter(title: "Item") var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try ProfileStore.shared()
        try store.update { try $0.questBook.capture(text) }
        return .result(dialog: "Saved to the SoloQuest inbox.")
    }
}

struct SoloQuestShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CaptureSoloQuestItem(), phrases: [
            "Capture a task in \(.applicationName)",
            "Add to my \(.applicationName) inbox"
        ], shortTitle: "Quick capture", systemImageName: "tray")
    }
}
