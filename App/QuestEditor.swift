import SwiftUI

struct QuestEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var quest: Quest
    @State private var validation: String?

    init(model: ProfileModel, quest: Quest) {
        self.model = model
        _quest = State(initialValue: quest)
    }

    private var book: QuestBook { model.profile.questBook }
    private var existing: Quest? { book.quests.first { $0.id == quest.id } }

    var body: some View {
        NavigationStack {
            Form {
                if let validation {
                    Section { Label(validation, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                }
                Section("Quest") {
                    TextField("Title", text: $quest.title)
                    TextField("Description", text: $quest.details, axis: .vertical)
                    TextField("Category", text: $quest.category)
                    Picker("Icon", selection: $quest.icon) {
                        Label("Flag", systemImage: "flag").tag("flag")
                        Label("Book", systemImage: "book").tag("book")
                        Label("Running", systemImage: "figure.run").tag("figure.run")
                        Label("Target", systemImage: "target").tag("target")
                        Label("Star", systemImage: "star").tag("star")
                    }
                    Picker("Period", selection: $quest.period) {
                        ForEach(QuestPeriod.allCases) { Text($0.title).tag($0) }
                    }
                    .disabled(existing != nil)
                    Picker("Difficulty", selection: $quest.difficulty) {
                        ForEach(QuestDifficulty.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    Toggle("High priority", isOn: $quest.priority)
                }
                Section("Schedule") {
                    DatePicker("Start date", selection: start, displayedComponents: .date)
                    if quest.period == .daily {
                        recurrence
                    } else {
                        DatePicker("Deadline", selection: deadline, displayedComponents: .date)
                    }
                    Toggle("Paused", isOn: $quest.paused)
                    Toggle("Reminder", isOn: reminderEnabled)
                    if quest.reminder != nil {
                        DatePicker("Reminder time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                    if quest.reminder != nil && quest.period != .daily {
                        Text("Reminder fires on the deadline day.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Progress") {
                    Picker("Measurement", selection: $quest.measure) {
                        ForEach(QuestMeasure.allCases) { Text($0.title).tag($0) }
                    }
                    if quest.measure.usesAmount {
                        TextField("Target", value: $quest.target, format: .number).keyboardType(.decimalPad)
                        TextField("Unit, such as minutes", text: $quest.unit)
                    }
                    let parents = book.quests.filter { book.canLink(quest.period, to: $0) }
                    if !parents.isEmpty {
                        Picker("Parent goal", selection: $quest.parentID) {
                            Text("None").tag(UUID?.none)
                            ForEach(parents) { Text($0.title).tag(Optional($0.id)) }
                        }
                        if quest.parentID != nil {
                            TextField("Progress per completion", value: $quest.parentCredit, format: .number)
                                .keyboardType(.decimalPad)
                        }
                    }
                }
                rewards
                Section("Milestones and subtasks") {
                    ForEach($quest.subtasks) { $subtask in
                        TextField("Subtask", text: $subtask.title)
                    }
                    .onDelete { quest.subtasks.remove(atOffsets: $0) }
                    Button("Add subtask", systemImage: "plus") { quest.subtasks.append(.init(title: "")) }
                }
                Section("Notes") {
                    TextField("Notes", text: $quest.notes, axis: .vertical)
                }
            }
            .navigationTitle(existing == nil ? "New quest" : "Edit quest")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: quest.period) { _, period in
                if let parent = book.quests.first(where: { $0.id == quest.parentID }),
                   !book.canLink(period, to: parent) { quest.parentID = nil }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private var rewards: some View {
        Section("Rewards") {
            let settings = model.profile.progression.settings
            let base = settings.reward(for: quest)
            Toggle("Custom XP and gold", isOn: Binding(
                get: { quest.customXP != nil || quest.customGold != nil },
                set: { enabled in
                    quest.customXP = enabled ? base.xp : nil
                    quest.customGold = enabled ? base.gold : nil
                }
            ))
            if quest.customXP != nil {
                Stepper("XP: \(quest.customXP ?? 0)", value: binding(\.customXP), in: 0...100_000)
                Stepper("Gold: \(quest.customGold ?? 0)", value: binding(\.customGold), in: 0...100_000)
            } else {
                Text("\(base.xp) XP · \(base.gold) gold").foregroundStyle(.secondary)
            }
            Stepper("Health reward: \(quest.healthReward ?? 0)", value: binding(\.healthReward), in: 0...100)
            let skills = model.profile.progression.skills
            ForEach(skills.filter { !$0.archived || quest.skillWeights?[$0.id] != nil }) { skill in
                let weight = quest.skillWeights?[skill.id] ?? 0
                Stepper("\(skill.name): \(weight)%", value: Binding(
                    get: { quest.skillWeights?[skill.id] ?? 0 },
                    set: { value in
                        var weights = quest.skillWeights ?? [:]
                        weights[skill.id] = value == 0 ? nil : value
                        quest.skillWeights = weights
                    }
                ), in: 0...100, step: 5)
            }
            if let weights = quest.skillWeights, !weights.isEmpty {
                Text("Allocated: \(weights.values.reduce(0, +))% of 100%").foregroundStyle(.secondary)
            }
        }
    }

    private func binding(_ field: WritableKeyPath<Quest, Int?>) -> Binding<Int> {
        Binding(get: { quest[keyPath: field] ?? 0 }, set: { quest[keyPath: field] = $0 })
    }

    @ViewBuilder
    private var recurrence: some View {
        Picker("Repeat", selection: $quest.recurrence) {
            ForEach(Recurrence.allCases) { Text($0.title).tag($0) }
        }
        if quest.recurrence == .weekdays {
            let calendar = QuestDay.calendar
            ForEach(0..<7) { offset in
                let index = (calendar.firstWeekday - 1 + offset) % 7
                let weekday = index + 1
                Toggle(calendar.weekdaySymbols[index], isOn: Binding(
                    get: { quest.weekdays.contains(weekday) },
                    set: { enabled in
                        if enabled { quest.weekdays.insert(weekday) }
                        else { quest.weekdays.remove(weekday) }
                    }
                ))
            }
        }
        if quest.recurrence == .interval {
            Stepper("Every \(quest.interval) days", value: $quest.interval, in: 2...365)
        }
    }

    private var start: Binding<Date> {
        Binding(get: { quest.start.date() ?? .now }, set: { quest.start = QuestDay($0) })
    }

    private var deadline: Binding<Date> {
        Binding(get: { quest.deadline?.date() ?? quest.start.date() ?? .now },
                set: { quest.deadline = QuestDay($0) })
    }

    private var reminderEnabled: Binding<Bool> {
        Binding(get: { quest.reminder != nil },
                set: { quest.reminder = $0 ? QuestReminder(hour: 9, minute: 0) : nil })
    }

    private var reminderTime: Binding<Date> {
        Binding {
            let reminder = quest.reminder ?? QuestReminder(hour: 9, minute: 0)
            return QuestDay.calendar.date(bySettingHour: reminder.hour, minute: reminder.minute, second: 0,
                                          of: .now) ?? .now
        } set: { date in
            let parts = QuestDay.calendar.dateComponents([.hour, .minute], from: date)
            quest.reminder = QuestReminder(hour: parts.hour ?? 9, minute: parts.minute ?? 0)
        }
    }

    private func save() {
        var edited = quest
        if edited.period != .daily && edited.deadline == nil { edited.deadline = edited.start }
        do {
            if let weights = edited.skillWeights, !weights.isEmpty, weights.values.reduce(0, +) != 100 {
                throw ProgressionError.weights
            }
            var preview = book
            try preview.save(edited)
            let ask = edited.reminder != nil && existing?.reminder == nil
            if model.changeQuests({ try $0.save(edited) }, requestReminderPermission: ask) {
                dismiss()
            }
        } catch {
            validation = error.localizedDescription
        }
    }
}
