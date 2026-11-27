import SwiftUI

struct NotificationSettingsScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft = NotificationPreferences()

    var body: some View {
        Form {
            Toggle("Allow SoloQuest reminders", isOn: $draft.enabled)
            Group {
                Section("Quests") {
                    Toggle("Daily quest reminders", isOn: $draft.dailyQuests)
                    Toggle("Deadline day reminders", isOn: $draft.deadlines)
                    Toggle("One day before deadlines", isOn: $draft.upcoming)
                    Toggle("One day after missed deadlines", isOn: $draft.overdue)
                }
                Section("Reviews") {
                    Toggle("End-of-day", isOn: $draft.dailyReview)
                    Toggle("Weekly", isOn: $draft.weeklyReview)
                    Toggle("Monthly", isOn: $draft.monthlyReview)
                    DatePicker("Review time", selection: time($draft.reviewMinute), displayedComponents: .hourAndMinute)
                }
                Section("Character") {
                    Toggle("Health alerts", isOn: $draft.health)
                    Toggle("Achievement unlocks", isOn: $draft.achievements)
                }
                Section("Quiet hours") {
                    Toggle("Quiet hours", isOn: $draft.quiet)
                    if draft.quiet {
                        DatePicker("Start", selection: time($draft.quietStart), displayedComponents: .hourAndMinute)
                        DatePicker("End", selection: time($draft.quietEnd), displayedComponents: .hourAndMinute)
                        Text("Alerts due during these hours are skipped.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(!draft.enabled)
        }
        .navigationTitle("Notifications")
        .onAppear { draft = model.profile.notificationPreferences }
        .toolbar {
            Button("Save") { model.saveNotificationPreferences(draft) }
                .disabled(draft == model.profile.notificationPreferences)
        }
    }

    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding {
            let value = minutes.wrappedValue
            return QuestDay.calendar.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: .now) ?? .now
        } set: {
            let calendar = QuestDay.calendar
            minutes.wrappedValue = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0)
        }
    }
}
