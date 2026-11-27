import SwiftUI

struct UpcomingQuestSchedule: View {
    @ObservedObject var model: ProfileModel
    @State private var date = Date.now

    var body: some View {
        let day = QuestDay(date)
        let book = model.profile.questBook
        let tasks = book.visible(.daily, today: day)
        List {
            DatePicker("Date", selection: $date, displayedComponents: .date)
            Section("Scheduled tasks") {
                if tasks.isEmpty {
                    Text("No tasks scheduled for this day.").foregroundStyle(.secondary)
                }
                ForEach(tasks) { task in
                    let status = book.record(for: task, on: day)?.status
                    LabeledContent(task.title, value: status?.rawValue.capitalized ?? task.recurrence.title)
                }
            }
        }
        .navigationTitle("Upcoming schedule")
    }
}

struct RepeatQuestEditor: View {
    @ObservedObject var model: ProfileModel
    let quest: Quest
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now

    private var tomorrow: Date {
        let calendar = QuestDay.calendar
        let today = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(quest.title)
                DatePicker("Repeat date", selection: $date, in: tomorrow..., displayedComponents: .date)
                Text("The task starts fresh on the selected date. An existing occurrence on that date is reused.")
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("Repeat task")
            .onAppear { date = max(date, tomorrow) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Repeat") {
                        if model.changeQuests({ _ = try $0.repeatTask(quest.id, on: QuestDay(date)) }) {
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}
