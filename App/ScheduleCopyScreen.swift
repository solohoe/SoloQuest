import SwiftUI

struct ScheduleCopyScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var source = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    @State private var target = Date.now
    @State private var days = 1
    @State private var preview: CopyPreview?

    var body: some View {
        Form {
            DatePicker("Copy from", selection: $source, displayedComponents: .date)
            DatePicker("Copy to", selection: $target, in: Calendar.current.startOfDay(for: .now)...,
                       displayedComponents: .date)
            Picker("Length", selection: $days) {
                Text("One day").tag(1)
                Text("Seven days").tag(7)
            }
            Button("Preview schedule") {
                let start = QuestDay(source)
                let book = model.profile.questBook
                let rows = book.previewCopy(from: start, to: QuestDay(target), days: days)
                    .filter { book.matchesLifeProfile($0.task.lifeProfileID) }
                preview = CopyPreview(start: start, rows: rows)
            }
        }
        .navigationTitle("Copy schedule")
        .sheet(item: $preview) { CopyPreviewScreen(model: model, preview: $0) }
    }
}

private struct CopyPreview: Identifiable {
    let id = UUID()
    let start: QuestDay
    let rows: [ScheduleCopyRow]
}

private struct CopyPreviewScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    let preview: CopyPreview
    @State private var selected: Set<String> = []
    @State private var routineName = ""
    @State private var notice: String?

    var body: some View {
        let rows = preview.rows.filter { selected.contains($0.id) }
        NavigationStack {
            List {
                Section("Tasks") {
                    if preview.rows.isEmpty { Text("No tasks were scheduled in this range.").foregroundStyle(.secondary) }
                    ForEach(preview.rows) { row in
                        Toggle(isOn: Binding(
                            get: { selected.contains(row.id) },
                            set: { if $0 { selected.insert(row.id) } else { selected.remove(row.id) } }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.task.title)
                                if let date = row.to.date() {
                                    Text(date, format: .dateTime.weekday().month().day()).font(.caption)
                                }
                                if row.duplicate { Text("Already scheduled").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
                if !preview.rows.isEmpty {
                    Section("Reuse later") {
                        TextField("Routine name", text: $routineName)
                        Button("Save selection as routine") {
                            if model.changeQuests({
                                try $0.saveSchedule(rows, start: preview.start, name: routineName)
                            }) { notice = "Routine saved." }
                        }
                        .disabled(rows.isEmpty || routineName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if let notice { Text(notice).foregroundStyle(.secondary) }
            }
            .navigationTitle("Schedule preview")
            .onAppear { selected = Set(preview.rows.map(\.id)) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Copy") {
                        var added = 0
                        if model.changeQuests({ added = try $0.copySchedule(rows) }) {
                            notice = added == 0 ? "The selected tasks were already scheduled." : "\(added) tasks added."
                        }
                    }
                    .disabled(rows.isEmpty)
                }
            }
        }
    }
}
