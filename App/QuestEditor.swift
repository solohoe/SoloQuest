import SwiftUI

struct QuestEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var quest: Quest
    @State private var validation: String?
    @State private var exceptionDate = Date.now
    let captureID: UUID?

    init(model: ProfileModel, quest: Quest, captureID: UUID? = nil) {
        self.model = model
        self.captureID = captureID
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
                    if !book.lifeWorkspace.profiles.isEmpty {
                        Picker("Life profile", selection: $quest.lifeProfileID) {
                            Text("Unassigned").tag(UUID?.none)
                            ForEach(book.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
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
                    Picker("Priority", selection: Binding(
                        get: { quest.planningPriority },
                        set: { level in
                            quest.priorityLevel = level
                            quest.priority = level == .high || level == .critical
                        }
                    )) {
                        ForEach(ProjectPriority.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    DisclosureGroup("Planning flags") {
                        Picker("Urgent", selection: $quest.urgentOverride) {
                            Text("Automatic").tag(Bool?.none)
                            Text("Yes").tag(Optional(true))
                            Text("No").tag(Optional(false))
                        }
                        Picker("Important", selection: $quest.importantOverride) {
                            Text("Automatic").tag(Bool?.none)
                            Text("Yes").tag(Optional(true))
                            Text("No").tag(Optional(false))
                        }
                    }
                }
                Section("Schedule") {
                    DatePicker("Start date", selection: start, displayedComponents: .date)
                    if quest.period == .daily {
                        recurrence
                    } else {
                        DatePicker("Deadline", selection: deadline, displayedComponents: .date)
                    }
                    if quest.period == .daily {
                        Picker("If unfinished", selection: $quest.unfinishedPolicy) {
                            Text("Use default").tag(UnfinishedPolicy?.none)
                            ForEach(UnfinishedPolicy.allCases) { policy in
                                Text(policy.title).tag(Optional(policy))
                            }
                        }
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
                projectSettings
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
            .onChange(of: quest.projectID) { _, id in
                quest.projectColumnID = nil
                quest.prerequisiteIDs = nil
                if let profile = book.allProjects.first(where: { $0.id == id })?.lifeProfileID {
                    quest.lifeProfileID = profile
                }
            }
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

    private var projectSettings: some View {
        Section("Project and time") {
            Picker("Project", selection: $quest.projectID) {
                Text("None").tag(UUID?.none)
                ForEach(book.allProjects.filter { $0.status != .archived || $0.id == quest.projectID }) {
                    Text($0.name).tag(Optional($0.id))
                }
            }
            TextField("Estimated minutes", value: binding(\.estimatedMinutes), format: .number)
                .keyboardType(.numberPad)
            if let project = book.project(for: quest) {
                Picker("Board column", selection: $quest.projectColumnID) {
                    Text("Default column").tag(UUID?.none)
                    ForEach(project.columns) { Text($0.name).tag(Optional($0.id)) }
                }
                let candidates = book.quests.filter { $0.projectID == project.id && $0.id != quest.id }
                if !candidates.isEmpty {
                    DisclosureGroup("Prerequisite tasks") {
                        ForEach(candidates) { task in
                            Toggle(task.title, isOn: Binding(
                                get: { quest.prerequisiteIDs?.contains(task.id) == true },
                                set: { selected in
                                    var ids = quest.prerequisiteIDs ?? []
                                    if selected { ids.insert(task.id) } else { ids.remove(task.id) }
                                    quest.prerequisiteIDs = ids
                                }
                            ))
                        }
                    }
                }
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
        if quest.recurrence == .weekdays || quest.recurrence == .alternating {
            if quest.recurrence == .alternating { Text("Week A").font(.subheadline.weight(.semibold)) }
            weekdayOptions(selected: $quest.weekdays)
            if quest.recurrence == .alternating {
                Text("Week B").font(.subheadline.weight(.semibold))
                weekdayOptions(selected: option(\.alternateWeekdays))
            }
        }
        if [.interval, .intervalWeeks, .intervalMonths].contains(quest.recurrence) {
            let unit = quest.recurrence == .interval ? "days" : quest.recurrence == .intervalWeeks ? "weeks" : "months"
            Stepper("Every \(quest.interval) \(unit)", value: $quest.interval, in: 1...365)
        }
        if quest.recurrence == .firstWeekday || quest.recurrence == .lastWeekday {
            Picker("Weekday", selection: option(\.monthWeekday)) {
                ForEach(1...7, id: \.self) { index in
                    Text(QuestDay.calendar.weekdaySymbols[index - 1]).tag(index)
                }
            }
        }
        if quest.recurrence != .once {
            DisclosureGroup("End date and exceptions") {
                Toggle("Ends on a date", isOn: Binding(
                    get: { quest.recurrenceOptions?.end != nil },
                    set: { option(\.end).wrappedValue = $0 ? quest.start : nil }
                ))
                if quest.recurrenceOptions?.end != nil {
                    DatePicker("Last eligible date", selection: Binding(
                        get: { quest.recurrenceOptions?.end?.date() ?? .now },
                        set: { option(\.end).wrappedValue = QuestDay($0) }
                    ), displayedComponents: .date)
                }
                DatePicker("Date to exclude", selection: $exceptionDate, displayedComponents: .date)
                Button("Exclude date", systemImage: "calendar.badge.minus") {
                    option(\.excluded).wrappedValue.insert(QuestDay(exceptionDate))
                }
                let excluded = (quest.recurrenceOptions?.excluded ?? []).sorted()
                ForEach(excluded, id: \.self) { day in
                    if let date = day.date() {
                        LabeledContent {
                            Button("Remove") { option(\.excluded).wrappedValue.remove(day) }
                        } label: {
                            Text(date, format: .dateTime.year().month().day())
                        }
                    }
                }
            }
        }
    }

    private func weekdayOptions(selected: Binding<Set<Int>>) -> some View {
        let calendar = QuestDay.calendar
        return ForEach(0..<7) { offset in
            let index = (calendar.firstWeekday - 1 + offset) % 7
            let weekday = index + 1
            Toggle(calendar.weekdaySymbols[index], isOn: Binding(
                get: { selected.wrappedValue.contains(weekday) },
                set: { enabled in
                    if enabled { selected.wrappedValue.insert(weekday) }
                    else { selected.wrappedValue.remove(weekday) }
                }
            ))
        }
    }

    private func option<Value>(_ field: WritableKeyPath<RecurrenceOptions, Value>) -> Binding<Value> {
        Binding {
            (quest.recurrenceOptions ?? RecurrenceOptions())[keyPath: field]
        } set: { value in
            var options = quest.recurrenceOptions ?? RecurrenceOptions()
            options[keyPath: field] = value
            quest.recurrenceOptions = options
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
            if model.changeQuests({ book in
                if let captureID { try book.convertCapture(captureID, to: edited) }
                else { try book.save(edited) }
            }, requestReminderPermission: ask) {
                dismiss()
            }
        } catch {
            validation = error.localizedDescription
        }
    }
}
