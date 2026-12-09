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

    @State private var showMore = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                if let validation {
                    Section { Label(validation, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
                }
                Section {
                    TextField("Title", text: $quest.title)
                        .font(.headline)
                        .focused($titleFocused)
                    TextField("Notes", text: $quest.details, axis: .vertical)
                        .lineLimit(1...4)
                }
                Section {
                    if existing == nil {
                        Picker("Type", selection: $quest.period) {
                            ForEach(QuestPeriod.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    DatePicker(quest.period == .daily && quest.recurrence == .once ? "Date" : "Starts",
                               selection: start, displayedComponents: .date)
                    if quest.period == .daily {
                        recurrence
                        nextDue
                        Toggle("Time", isOn: timeEnabled)
                        if quest.time != nil {
                            DatePicker("At", selection: timeOfDay, displayedComponents: .hourAndMinute)
                        }
                    } else {
                        DatePicker("Deadline", selection: deadline, displayedComponents: .date)
                    }
                    Toggle("Reminder", isOn: reminderEnabled)
                    if quest.reminder != nil {
                        DatePicker("Reminder time", selection: reminderTime, displayedComponents: .hourAndMinute)
                        if quest.period != .daily {
                            Text("Reminder fires on the deadline day.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if quest.period == .daily {
                    Section {
                        Toggle("Keep until done", isOn: Binding(
                            get: { book.keepsUntilDone(quest) },
                            set: { book.setKeepsUntilDone($0, for: &quest) }
                        ))
                        Toggle("Show on widgets", isOn: Binding(
                            get: { quest.showOnWidgets == true },
                            set: { quest.showOnWidgets = $0 ? true : nil }
                        ))
                    } footer: {
                        Text("Keep until done moves an unfinished task to the next day with its progress until you finish it. When you choose tasks to show on widgets, the Home Screen and Lock Screen widgets show only those.")
                    }
                }
                Section {
                    Toggle(quest.period == .daily ? "Daily time goal" : "Time goal", isOn: timeGoalEnabled)
                    if let minutes = quest.timeGoalMinutes {
                        Stepper(minutes >= 60 && minutes % 60 == 0 ? "\(minutes / 60) h" : minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min",
                                value: Binding(get: { minutes }, set: { quest.target = Decimal($0) }), in: 5...600, step: 5)
                    }
                } footer: {
                    if quest.timeGoalMinutes != nil {
                        Text("Tap the task's circle to start a focus timer. Focus and study time count toward the goal, and the task completes itself when the time is reached.")
                    }
                }
                Section {
                    Picker("Priority", selection: Binding(
                        get: { quest.planningPriority },
                        set: { level in
                            quest.priorityLevel = level
                            quest.priority = level == .high || level == .critical
                        }
                    )) {
                        ForEach(ProjectPriority.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    skillPicker
                    if !book.lifeWorkspace.profiles.isEmpty {
                        Picker("Life profile", selection: $quest.lifeProfileID) {
                            Text("Unassigned").tag(UUID?.none)
                            ForEach(book.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                    if !book.allProjects.isEmpty {
                        Picker("Project", selection: $quest.projectID) {
                            Text("None").tag(UUID?.none)
                            ForEach(book.allProjects.filter { $0.status != .archived || $0.id == quest.projectID }) {
                                Text($0.name).tag(Optional($0.id))
                            }
                        }
                    }
                }
                Section("Steps") {
                    ForEach($quest.subtasks) { $subtask in
                        TextField("Step", text: $subtask.title)
                    }
                    .onDelete { quest.subtasks.remove(atOffsets: $0) }
                    Button("Add step", systemImage: "plus") { quest.subtasks.append(.init(title: "")) }
                }
                Section {
                    Button {
                        withAnimation { showMore.toggle() }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("More options").foregroundStyle(Color.primary)
                                Text(rewardSummary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: showMore ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                        }
                    }
                }
                if showMore { advanced }
            }
            .navigationTitle(existing == nil ? "New task" : "Edit task")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if existing == nil {
                    if quest.skillWeights == nil { TaskDefaults.apply(to: &quest, skills: model.profile.progression.skills) }
                    if quest.title.isEmpty { titleFocused = true }
                }
                showMore = existing.map(TaskDefaults.usesAdvancedOptions) ?? false
            }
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
                if period != .daily && (quest.deadline == nil || existing == nil) { quest.deadline = defaultDeadline(for: period) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(quest.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private var rewardSummary: String {
        let reward = model.profile.progression.settings.reward(for: quest)
        let skills = model.profile.progression.skills.filter { quest.skillWeights?[$0.id] != nil }.map(\.name)
        var text = "\(reward.xp) XP · \(reward.gold) gold"
        if !skills.isEmpty { text += " · " + skills.joined(separator: ", ") }
        return text
    }

    private func defaultDeadline(for period: QuestPeriod) -> QuestDay? {
        period.defaultDeadline()
    }

    @ViewBuilder
    private var advanced: some View {
        rewards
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
                Picker("Counts toward goal", selection: $quest.parentID) {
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
        Section("Details") {
            TextField("Category", text: $quest.category)
            Picker("Icon", selection: $quest.icon) {
                Label("Flag", systemImage: "flag").tag("flag")
                Label("Book", systemImage: "book").tag("book")
                Label("Running", systemImage: "figure.run").tag("figure.run")
                Label("Target", systemImage: "target").tag("target")
                Label("Star", systemImage: "star").tag("star")
            }
            if existing != nil {
                LabeledContent("Type", value: quest.period.title)
            }
            if quest.period == .daily {
                Picker("If unfinished", selection: $quest.unfinishedPolicy) {
                    Text("Use default").tag(UnfinishedPolicy?.none)
                    ForEach(UnfinishedPolicy.allCases) { policy in
                        Text(policy.title).tag(Optional(policy))
                    }
                }
            }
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
            Toggle("Paused", isOn: $quest.paused)
            TextField("Private notes", text: $quest.notes, axis: .vertical)
        }
    }

    private var projectSettings: some View {
        Section("Time and project") {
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
        Section {
            let settings = model.profile.progression.settings
            let base = settings.reward(for: quest)
            Picker("Difficulty", selection: $quest.difficulty) {
                ForEach(QuestDifficulty.allCases) { Text($0.rawValue.capitalized).tag($0) }
            }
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
        } header: {
            Text("Rewards")
        } footer: {
            Text("New tasks reuse the difficulty and skills you chose last time.")
        }
    }

    /// Picks the one skill a task trains. Splitting XP between several skills stays under More options.
    private var skillPicker: some View {
        let skills = model.profile.progression.skills.filter { !$0.archived || quest.skillWeights?[$0.id] != nil }
        let weights = (quest.skillWeights ?? [:]).filter { $0.value > 0 }
        let split = "split"
        return Picker(selection: Binding(
            get: { weights.isEmpty ? "" : weights.count == 1 ? weights.keys.first?.uuidString ?? "" : split },
            set: { choice in
                if choice.isEmpty {
                    quest.skillWeights = [:]
                } else if let id = UUID(uuidString: choice) {
                    quest.skillWeights = [id: 100]
                }
            }
        )) {
            Text("None").tag("")
            ForEach(skills) { skill in
                Label(skill.name, systemImage: skill.icon).tag(skill.id.uuidString)
            }
            if weights.count > 1 {
                Text("Split between \(weights.count) skills").tag(split)
            }
        } label: {
            Text("Skill")
        }
    }

    private func binding(_ field: WritableKeyPath<Quest, Int?>) -> Binding<Int> {
        Binding(get: { quest[keyPath: field] ?? 0 }, set: { quest[keyPath: field] = $0 })
    }

    @ViewBuilder
    private var recurrence: some View {
        Picker("Repeat", selection: $quest.recurrence) {
            let common: [Recurrence] = [.once, .everyDay, .workdays, .weekdays, .weekly, .monthly, .yearly]
            ForEach(common) { Text($0.title).tag($0) }
            Section("More patterns") {
                ForEach(Recurrence.allCases.filter { !common.contains($0) }) { Text($0.title).tag($0) }
            }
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

    /// When this task next appears, so repeats that skip today don't look like the task vanished.
    @ViewBuilder
    private var nextDue: some View {
        let today = QuestDay()
        if let next = quest.nextScheduledDay(from: today, draft: true) {
            if next != today {
                Label("Next: " + (next.date()?.formatted(.dateTime.weekday(.wide).month().day()) ?? next.widgetKey),
                      systemImage: "calendar")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } else if !quest.paused {
            Label("No upcoming days. Check the repeat settings.", systemImage: "exclamationmark.triangle")
                .font(.footnote).foregroundStyle(.orange)
        }
    }

    private var timeGoalEnabled: Binding<Bool> {
        Binding(get: { quest.measure == .duration }, set: { on in
            if on {
                quest.measure = .duration
                quest.unit = "minutes"
                if quest.target < 5 { quest.target = 30 }
            } else {
                quest.measure = .checklist
                quest.target = 1
                quest.unit = ""
            }
        })
    }

    /// Turning on a time also sets a reminder for that moment, which can be switched off separately.
    private var timeEnabled: Binding<Bool> {
        Binding(get: { quest.time != nil }, set: { on in
            if on {
                let start = quest.reminder.map { $0.hour * 60 + $0.minute } ?? 9 * 60
                quest.time = start
                quest.reminder = QuestReminder(hour: start / 60, minute: start % 60)
            } else {
                quest.time = nil
            }
        })
    }

    private var timeOfDay: Binding<Date> {
        Binding {
            let minutes = quest.time ?? 9 * 60
            return QuestDay.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let parts = QuestDay.calendar.dateComponents([.hour, .minute], from: date)
            let minutes = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
            let previous = quest.time
            quest.time = minutes
            if let reminder = quest.reminder, previous == reminder.hour * 60 + reminder.minute {
                quest.reminder = QuestReminder(hour: minutes / 60, minute: minutes % 60)
            }
        }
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
            let isNew = existing == nil
            if model.changeQuests({ book in
                if let captureID { try book.convertCapture(captureID, to: edited) }
                else { try book.save(edited) }
            }, requestReminderPermission: ask) {
                if isNew { TaskDefaults.remember(edited) }
                dismiss()
            }
        } catch {
            validation = error.localizedDescription
        }
    }
}
