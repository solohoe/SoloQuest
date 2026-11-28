import SwiftUI

struct CaptureScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var input = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Task, idea or reminder", text: $input, axis: .vertical).focused($focused)
                let profile = model.profile.questBook.activeLifeProfile
                if let profile { LabeledContent("Profile", value: profile.name) }
            }
            .navigationTitle("Quick capture")
            .onAppear { focused = true }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save to inbox") {
                        if model.changeQuests({ try $0.capture(input) }) { dismiss() }
                    }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct InboxScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var showingCapture = false

    var body: some View {
        let book = model.profile.questBook
        let items = book.lifeWorkspace.captures.filter { book.matchesLifeProfile($0.lifeProfileID) }
        List {
            Section("Inbox") {
                if items.allSatisfy(\.note) { Text("No items to process.").foregroundStyle(.secondary) }
                ForEach(items.filter { !$0.note }.reversed()) { item in
                    NavigationLink(item.text) { CaptureDetail(model: model, item: item) }
                }
            }
            if items.contains(where: \.note) {
                Section("Notes") {
                    ForEach(items.filter(\.note).reversed()) { item in
                        Text(item.text).textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("Inbox")
        .toolbar {
            Button("Quick capture", systemImage: "plus") { showingCapture = true }
        }
        .sheet(isPresented: $showingCapture) { CaptureScreen(model: model) }
    }
}

struct CaptureDetail: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    let item: CaptureItem
    @State private var interpret = true
    @State private var showQuest = false
    @State private var quest: Quest?
    @State private var project: TaskProject?
    @State private var confirmDiscard = false

    var body: some View {
        let suggestion = interpret ? CaptureSuggestion.parse(item.text)
            : CaptureSuggestion(title: item.text, start: QuestDay())
        List {
            Section { Text(item.text).textSelection(.enabled) }
            Section("Scheduling preview") {
                Toggle("Interpret dates and recurrence", isOn: $interpret)
                LabeledContent("Title", value: suggestion.title)
                if let date = suggestion.start.date() {
                    LabeledContent("Starts") { Text(date, format: .dateTime.weekday().month().day()) }
                }
                LabeledContent("Repeat", value: suggestion.recurrence.title)
                if let minutes = suggestion.minutes { LabeledContent("Duration", value: "\(minutes) min") }
            }
            Section("Convert to") {
                Button("Daily task") { edit(suggestion, as: .daily) }
                Button("Weekly goal") { edit(suggestion, as: .weekly) }
                Button("Monthly goal") { edit(suggestion, as: .monthly) }
                Button("Yearly goal") { edit(suggestion, as: .yearly) }
                Button("Project") {
                    project = TaskProject(name: suggestion.title, lifeProfileID: item.lifeProfileID, start: suggestion.start)
                }
                Button("Reminder") { edit(suggestion, as: .daily, reminder: true) }
                Button("Task template") {
                    let task = suggestion.task(period: .daily, profile: item.lifeProfileID)
                    if model.changeQuests({ try $0.convertCaptureToTemplate(item.id, task: task) }) { dismiss() }
                }
                Button("Keep as note") {
                    if model.changeQuests({ $0.keepCaptureAsNote(item.id) }) { dismiss() }
                }
            }
            Button("Discard inbox item", role: .destructive) { confirmDiscard = true }
        }
        .navigationTitle("Inbox item")
        .sheet(isPresented: $showQuest, onDismiss: {
            if !model.profile.questBook.lifeWorkspace.captures.contains(where: { $0.id == item.id }) { dismiss() }
        }) {
            if let quest { QuestEditor(model: model, quest: quest, captureID: item.id) }
        }
        .sheet(item: $project, onDismiss: {
            if !model.profile.questBook.lifeWorkspace.captures.contains(where: { $0.id == item.id }) { dismiss() }
        }) {
            ProjectEditor(model: model, initial: $0, captureID: item.id)
        }
        .confirmationDialog("Discard this inbox item?", isPresented: $confirmDiscard) {
            Button("Discard", role: .destructive) {
                if model.changeQuests({ $0.removeCapture(item.id) }) { dismiss() }
            }
        }
    }

    private func edit(_ suggestion: CaptureSuggestion, as period: QuestPeriod, reminder: Bool = false) {
        quest = suggestion.task(period: period, profile: item.lifeProfileID, reminder: reminder,
                                projects: model.profile.questBook.allProjects)
        showQuest = true
    }
}
