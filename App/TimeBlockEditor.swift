import SwiftUI

struct TimeBlockEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var block: TimeBlock
    @State private var confirmDelete = false
    let restrictedProjectID: UUID?

    init(model: ProfileModel, initial: TimeBlock, restrictedProjectID: UUID?) {
        self.model = model
        self.restrictedProjectID = restrictedProjectID
        _block = State(initialValue: initial)
    }

    private var book: QuestBook { model.profile.questBook }

    var body: some View {
        NavigationStack {
            Form {
                timing
                links
                recurrence
                Section("Notes") { TextField("Notes", text: $block.notes, axis: .vertical) }
                if book.timeBlocks.contains(where: { $0.id == block.id }) {
                    Button("Delete time block", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle("Time block")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.changeQuests({ try $0.saveBlock(block) }) { dismiss() }
                    }.disabled(block.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && block.taskID == nil)
                }
            }
            .confirmationDialog("Delete this time block?", isPresented: $confirmDelete) {
                Button("Delete time block", role: .destructive) {
                    if model.changeQuests({ $0.removeBlock(block.id) }) { dismiss() }
                }
            } message: {
                Text("If it repeats, this removes the whole series.")
            }
        }
    }

    private var timing: some View {
        Section("Time") {
            TextField("Title", text: $block.title)
            DatePicker("Date", selection: Binding(
                get: { block.day.date() ?? .now },
                set: { block.day = QuestDay($0) }
            ), displayedComponents: .date)
            DatePicker("Starts", selection: Binding(
                get: { TimeBlock.clock(block.startMinute, on: block.day) ?? .now },
                set: { value in
                    let parts = QuestDay.calendar.dateComponents([.hour, .minute], from: value)
                    block.startMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                    block.minutes = min(block.minutes, 1440 - block.startMinute)
                }
            ), displayedComponents: .hourAndMinute)
            TextField("Minutes", value: $block.minutes, format: .number).keyboardType(.numberPad)
        }
    }

    private var links: some View {
        let candidates = book.quests.filter {
            restrictedProjectID == nil || $0.projectID == restrictedProjectID
        }
        return Section("Links") {
            Picker("Task", selection: $block.taskID) {
                Text("None").tag(UUID?.none)
                ForEach(candidates) { Text($0.title).tag(Optional($0.id)) }
            }
            if restrictedProjectID == nil && block.taskID == nil {
                Picker("Project", selection: $block.projectID) {
                    Text("None").tag(UUID?.none)
                    ForEach(book.allProjects) { Text($0.name).tag(Optional($0.id)) }
                }
                if block.projectID == nil {
                    Picker("Life profile", selection: $block.lifeProfileID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(book.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
            }
        }
    }

    private var recurrence: some View {
        Section("Repeat") {
            Picker("Schedule", selection: $block.recurrence) {
                ForEach([Recurrence.once, .everyDay, .workdays, .weekdays, .weekly, .biweekly, .monthly], id: \.self) {
                    Text($0.title).tag($0)
                }
            }
            if block.recurrence == .weekdays {
                ForEach(1...7, id: \.self) { day in
                    Toggle(QuestDay.calendar.weekdaySymbols[day - 1], isOn: Binding(
                        get: { block.weekdays.contains(day) },
                        set: { if $0 { block.weekdays.insert(day) } else { block.weekdays.remove(day) } }
                    ))
                }
            }
            if block.recurrence != .once {
                Toggle("Ends on a date", isOn: Binding(
                    get: { block.ends != nil },
                    set: { block.ends = $0 ? block.day : nil }
                ))
                if block.ends != nil {
                    DatePicker("Last date", selection: Binding(
                        get: { block.ends?.date() ?? .now }, set: { block.ends = QuestDay($0) }
                    ), displayedComponents: .date)
                }
                Text("Edits apply to the repeating block.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
