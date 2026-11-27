import SwiftUI

struct QuestMoveDraft: Identifiable {
    let id = UUID()
    let quest: Quest
    let source: QuestDay
    let reason: QuestMoveReason
}

struct TaskMoveEditor: View {
    @ObservedObject var model: ProfileModel
    let draft: QuestMoveDraft
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now

    private var firstDate: Date {
        let calendar = QuestDay.calendar
        let today = calendar.startOfDay(for: .now)
        if draft.reason == .reschedule { return today }
        guard let source = draft.source.date(in: calendar),
              let next = calendar.date(byAdding: .day, value: 1, to: source) else { return today }
        return max(today, next)
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(draft.quest.title)
                DatePicker("New date", selection: $date, in: firstDate..., displayedComponents: .date)
                Text("Saved progress, checked subtasks and recorded time move with the task.")
                    .foregroundStyle(.secondary)
            }
            .navigationTitle(draft.reason == .continueWork ? "Continue task" : "Reschedule task")
            .onAppear { date = max(date, firstDate) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move") {
                        if model.changeQuests({
                            try $0.moveTask(draft.quest.id, from: draft.source,
                                            to: QuestDay(date), reason: draft.reason)
                        }) { dismiss() }
                    }
                    .disabled(QuestDay(date) == draft.source)
                }
            }
        }
    }
}

struct UnfinishedTaskSettings: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        Form {
            Picker("Default behavior", selection: Binding(
                get: { model.profile.questBook.defaultUnfinishedPolicy ?? .fresh },
                set: { policy in
                    _ = model.changeQuests {
                        $0.defaultUnfinishedPolicy = policy
                        $0.unfinishedCheckedThrough = QuestDay()
                    }
                }
            )) {
                ForEach(UnfinishedPolicy.allCases) { Text($0.title).tag($0) }
            }
            Text("SoloQuest handles one unfinished occurrence per task when it next processes a new day. A task’s own setting overrides this default.")
                .foregroundStyle(.secondary)
        }
        .navigationTitle("Unfinished tasks")
    }
}
