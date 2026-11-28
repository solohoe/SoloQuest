import SwiftUI

struct SettingsScreen: View {
    @ObservedObject var model: ProfileModel
    let editProfile: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("home.study") private var showStudy = true
    @AppStorage("home.upnext") private var showUpNext = true
    @AppStorage("home.deadlines") private var showDeadlines = true
    @AppStorage("home.planning") private var showPlanning = true
    @AppStorage("home.character") private var showCharacter = true
    @AppStorage("rewards.toasts") private var rewardToasts = true
    @AppStorage("feedback.haptics") private var haptics = true
    @AppStorage("rpg.animations") private var animations = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(action: editProfile) {
                        LabeledContent("Profile", value: model.profile.displayName)
                    }
                    NavigationLink("Life profiles") { LifeProfileScreen(model: model) }
                }
                Section {
                    Toggle("Up next suggestion", isOn: $showUpNext)
                    Toggle("Study and focus", isOn: $showStudy)
                    Toggle("Upcoming deadlines", isOn: $showDeadlines)
                    Toggle("Morning and evening planning", isOn: $showPlanning)
                    Toggle("Character summary", isOn: $showCharacter)
                } header: {
                    Text("Home sections")
                } footer: {
                    Text("Today’s tasks always appear on Home.")
                }
                Section {
                    Toggle("Show earned XP and gold", isOn: $rewardToasts)
                    Toggle("Haptic when completing a task", isOn: $haptics)
                    Toggle("Character animations", isOn: $animations)
                    NavigationLink("Progression settings") { ProgressionSettingsScreen(model: model) }
                } header: {
                    Text("Rewards and feedback")
                } footer: {
                    Text("Rewards are always recorded automatically. These switches only change how they are shown. SoloQuest plays no sounds, and character and achievement alerts stay off unless you turn them on in Notifications.")
                }
                Section("Planning") {
                    NavigationLink("Notifications") { NotificationSettingsScreen(model: model) }
                    NavigationLink("Calendar and Reminders") { ExternalSyncScreen(model: model) }
                    NavigationLink("Unfinished task settings") { UnfinishedTaskSettings(model: model) }
                }
                Section("Data") {
                    NavigationLink("Backup and restore") { BackupScreen(model: model) }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
