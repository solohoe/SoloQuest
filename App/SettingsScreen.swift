import SwiftUI

struct SettingsScreen: View {
    @ObservedObject var model: ProfileModel
    let editProfile: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("home.study") private var showStudy = true
    @AppStorage("home.deadlines") private var showDeadlines = true
    @AppStorage("home.planning") private var showPlanning = true
    @AppStorage("home.character") private var showCharacter = true
    @AppStorage("rewards.toasts") private var rewardToasts = true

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
                    NavigationLink("Progression settings") { ProgressionSettingsScreen(model: model) }
                } header: {
                    Text("Rewards")
                } footer: {
                    Text("Rewards are always recorded. This only controls the brief note shown after you earn them.")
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
