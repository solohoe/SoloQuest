import SwiftUI

struct QuestScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("tasks.completed") private var showCompleted = false
    @State private var period: QuestPeriod = .daily
    @State private var showAll = false
    @State private var capturing = false
    @State private var moving: QuestMoveDraft?
    @State private var draft: Quest?
    @State private var quickTitle = ""
    @State private var editMode: EditMode = .inactive
    @State private var shortcut: TaskShortcut?
    @FocusState private var adding: Bool

    var body: some View {
        TimelineView(.everyMinute) { context in
            list(now: context.date)
                .scrollDismissesKeyboard(.immediately)
        }
        .navigationTitle("Tasks")
        .environment(\.editMode, $editMode)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { LifeProfileMenu(model: model).labelStyle(.iconOnly) }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if editMode.isEditing {
                    Button("Done") { editMode = .inactive }
                } else {
                    moreMenu
                }
                Button("New task", systemImage: "plus") { draft = newTask() }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Close keyboard", systemImage: "keyboard.chevron.compact.down") { adding = false }
            }
        }
        .sheet(isPresented: $capturing) { CaptureScreen(model: model) }
        .sheet(item: $draft) { QuestEditor(model: model, quest: $0) }
        .sheet(item: $moving) { TaskMoveEditor(model: model, draft: $0) }
        .navigationDestination(item: $shortcut) { destination in
            switch destination {
            case .inbox: InboxScreen(model: model)
            case .calendar: CalendarScreen(model: model)
            case .projects: ProjectScreen(model: model)
            case .routines: PlanningLibraryScreen(model: model)
            }
        }
    }

    private var moreMenu: some View {
        Menu("More", systemImage: "ellipsis.circle") {
            Section {
                Button("Quick capture", systemImage: "tray.and.arrow.down") { capturing = true }
                Button("Reorder tasks", systemImage: "arrow.up.arrow.down") { editMode = .active }
                if period == .daily {
                    Toggle("Show paused and unscheduled", systemImage: "eye", isOn: $showAll)
                }
            }
            Section("Plan") {
                NavigationLink { WeeklyPlanningScreen(model: model) } label: { Label("Plan your week", systemImage: "calendar.badge.plus") }
                NavigationLink { PrioritiesScreen(model: model) } label: { Label("What to work on", systemImage: "scope") }
                NavigationLink { MorningBriefing(model: model) } label: { Label("Morning briefing", systemImage: "sunrise") }
                NavigationLink { EveningReview(model: model) } label: { Label("Evening review", systemImage: "moon") }
                NavigationLink { ScheduleCopyScreen(model: model) } label: { Label("Copy a day or week", systemImage: "doc.on.doc") }
                NavigationLink { UpcomingQuestSchedule(model: model) } label: { Label("Upcoming schedule", systemImage: "calendar.day.timeline.left") }
            }
            Section("Organize") {
                NavigationLink { WorkspaceSearchScreen(model: model) } label: { Label("Search", systemImage: "magnifyingglass") }
                NavigationLink { LifeProfileScreen(model: model) } label: { Label("Life profiles", systemImage: "person.2") }
                NavigationLink { PeriodicReviewScreen(model: model) } label: { Label("Period review", systemImage: "chart.bar") }
                NavigationLink { QuestHistory(model: model) } label: { Label("Task history", systemImage: "clock.arrow.circlepath") }
            }
        }
    }

    private func newTask() -> Quest {
        var quest = Quest()
        quest.period = period
        quest.recurrence = period == .daily ? .once : quest.recurrence
        if let profile = model.profile.questBook.activeLifeProfile {
            quest.lifeProfileID = profile.id
            if period == .daily {
                quest.recurrence = profile.defaultRecurrence
                quest.weekdays = profile.workdays
            }
        }
        quest.deadline = period.defaultDeadline()
        return quest
    }

    private var periodPicker: some View {
        Picker("Task period", selection: $period) {
            ForEach(QuestPeriod.allCases) { Text($0.title).tag($0) }
        }
    }

    private var shortcuts: some View {
        let inbox = model.profile.questBook.lifeWorkspace.captures.filter {
            !$0.note && model.profile.questBook.matchesLifeProfile($0.lifeProfileID)
        }.count
        // Separate borderless buttons, so a tap opens only the shortcut that was touched. Several plain
        // links in one list row would all fire together.
        return Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                shortcutButton(inbox > 0 ? "Inbox \(inbox)" : "Inbox", icon: "tray", destination: .inbox)
                shortcutButton("Calendar", icon: "calendar", destination: .calendar)
            }
            GridRow {
                shortcutButton("Projects", icon: "folder", destination: .projects)
                shortcutButton("Routines", icon: "repeat", destination: .routines)
            }
        }
        .font(.subheadline)
    }

    private func shortcutButton(_ title: String, icon: String, destination: TaskShortcut) -> some View {
        Button { shortcut = destination } label: {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.12), in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.borderless)
    }

    private func list(now: Date) -> some View {
        let day = QuestDay(now)
        let book = model.profile.questBook
        let source = showAll ? book.quests.filter { $0.period == period } : book.visible(period, today: day)
        let quests = book.agenda(source, at: now, showHidden: showAll)
        let isOpen: (Quest) -> Bool = { (book.record(for: $0, on: day)?.status ?? .open) == .open }
        let open = quests.filter(isOpen)
        let finished = quests.filter { !isOpen($0) }
        return List {
            Section {
                if dynamicTypeSize.isAccessibilitySize {
                    periodPicker.pickerStyle(.menu)
                } else {
                    periodPicker.pickerStyle(.segmented)
                }
                shortcuts
            }
            Section {
                ForEach(open) { quest in
                    TaskCheckRow(model: model, quest: quest, day: day)
                        .taskSwipeActions(model: model, quest: quest, day: day, moving: $moving)
                }
                .onMove { offsets, destination in
                    var order = open.map(\.id)
                    order.move(fromOffsets: offsets, toOffset: destination)
                    _ = model.changeQuests { $0.reorder(order) }
                }
                quickAdd(day: day)
            } header: {
                Text(period == .daily && !showAll ? "Today" : "\(period.title) tasks")
            } footer: {
                if quests.isEmpty {
                    Text(period == .daily && !showAll ? "No tasks scheduled today." : "No tasks yet.")
                }
            }
            if period == .daily && !showAll {
                let later = book.laterTasks(today: day)
                if !later.isEmpty {
                    Section {
                        ForEach(later) { item in
                            NavigationLink { QuestDetail(model: model, id: item.task.id) } label: {
                                LabeledContent {
                                    Text(item.next.date()?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? "")
                                } label: {
                                    Text(item.task.title)
                                    Text(item.task.recurrence.title).font(.caption)
                                }
                            }
                            .taskSwipeActions(model: model, quest: item.task, day: day, moving: $moving)
                        }
                    } header: {
                        Text("Later")
                    } footer: {
                        Text("Tasks that aren't due today, such as weekday tasks on a weekend, wait here until their next day.")
                    }
                }
            }
            if !finished.isEmpty {
                Section {
                    Button {
                        withAnimation { showCompleted.toggle() }
                    } label: {
                        Label(showCompleted ? "Hide completed" : "Show completed (\(finished.count))",
                              systemImage: showCompleted ? "chevron.up" : "chevron.down")
                            .font(.subheadline)
                    }
                    if showCompleted {
                        ForEach(finished) { quest in
                            TaskCheckRow(model: model, quest: quest, day: day)
                                .taskSwipeActions(model: model, quest: quest, day: day, moving: $moving)
                        }
                    }
                }
            }
        }
    }

    private func quickAdd(day: QuestDay) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            TextField(period == .daily ? "Add a task" : "Add a \(period.title.lowercased()) task", text: $quickTitle)
                .focused($adding)
                .submitLabel(.done)
                .onSubmit { addQuickTask(day: day) }
        }
    }

    /// Daily quick adds understand words like “tomorrow”. Monthly and yearly ones are due at the end of the period.
    private func addQuickTask(day: QuestDay) {
        let text = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            adding = false
            return
        }
        var task: Quest
        if period == .daily {
            task = CaptureSuggestion.parse(text).task(period: .daily, profile: model.profile.questBook.activeLifeProfile?.id,
                                                     projects: model.profile.questBook.allProjects)
        } else {
            task = newTask()
            task.title = text
        }
        TaskDefaults.apply(to: &task, skills: model.profile.progression.skills)
        if model.changeQuests({ try $0.save(task, today: day) }) {
            quickTitle = ""
            adding = true
        }
    }
}

private struct QuestRow: View {
    let quest: Quest
    let book: QuestBook
    let day: QuestDay

    var body: some View {
        let status = book.record(for: quest, on: day)?.status ?? .open
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: status == .complete ? "checkmark.circle.fill" : quest.icon)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(quest.title).fontWeight(quest.priority ? .semibold : .regular)
                if let detail = detail(status: status) {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func detail(status: QuestStatus) -> String? {
        if status != .open { return status.rawValue.capitalized }
        if quest.paused { return "Paused" }
        if quest.start > day { return "Upcoming" }
        if let deadline = quest.deadline, quest.period != .daily, let remaining = day.distance(to: deadline) {
            if remaining < 0 { return "Overdue" }
            if remaining == 0 { return "Due today" }
            return "\(remaining) days remaining"
        }
        return nil
    }
}

struct QuestDetail: View {
    @ObservedObject var model: ProfileModel
    let id: UUID
    @State private var draft: Quest?
    @State private var amount = Decimal.zero
    @State private var showingAmount = false
    @State private var repeating = false
    @State private var focusing = false
    @State private var moving: QuestMoveDraft?
    @State private var confirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let quest = model.profile.questBook.quests.first(where: { $0.id == id }) {
                details(quest, day: QuestDay(context.date))
            }
        }
        .sheet(item: $draft) { QuestEditor(model: model, quest: $0) }
    }

    private func details(_ quest: Quest, day: QuestDay) -> some View {
        let book = model.profile.questBook
        let record = book.record(for: quest, on: day)
        let status = record?.status ?? .open
        let active = quest.isScheduled(on: day)
        let editable = active && status == .open

        return List {
            Section {
                QuestRow(quest: quest, book: book, day: day)
                SkillShareRow(skills: quest.trainedSkills(in: model.profile.progression))
                if !quest.details.isEmpty { Text(quest.details) }
                if !quest.category.isEmpty { LabeledContent("Category", value: quest.category) }
                if let due = quest.deadline?.date(), quest.period != .daily {
                    LabeledContent("Deadline") { Text(due, format: .dateTime.year().month().day()) }
                }
            }
            if quest.period == .daily && quest.recurrence != .once {
                HabitSection(stats: book.habitStats(for: quest, through: day), today: day)
                if let missed = book.protectableDay(for: quest, today: day) {
                    let available = book.restDaysAvailable
                    Section {
                        Button("Use a rest day for \(missed.date()?.formatted(.dateTime.weekday(.wide)) ?? "the missed day")",
                               systemImage: "shield.lefthalf.filled") {
                            _ = model.changeQuests { try $0.protectStreak(quest.id, on: missed) }
                        }
                        .disabled(available == 0)
                    } header: {
                        Text("Protect your streak")
                    } footer: {
                        Text(available == 0
                             ? "You earn a rest day for every \(QuestBook.completionsPerRestDay) habit completions, up to \(QuestBook.restDayLimit)."
                             : "\(available) rest \(available == 1 ? "day" : "days") available. Using one excuses the missed day, so your streak continues.")
                    }
                }
            }
            Section("Focus") {
                Button("Focus on task", systemImage: "timer") { focusing = true }
                let actual = model.profile.study.trackedSeconds(for: quest.id)
                if actual > 0 { LabeledContent("Tracked time", value: studyClock(actual)) }
            }
            if quest.measure.usesAmount {
                Section("Progress") {
                    LabeledContent(quest.unit.isEmpty ? "Total" : quest.unit) {
                        Text("\(book.total(for: quest, on: day).formatted()) / \(quest.target.formatted())")
                    }
                    if quest.period != .daily {
                        NavigationLink("Goal forecast") { GoalForecastScreen(model: model, id: quest.id) }
                    }
                    Button("Set manual progress") {
                        amount = record?.amount ?? 0
                        showingAmount = true
                    }
                    .disabled(!editable)
                    if book.total(for: quest, on: day) != (record?.amount ?? 0) {
                        Text("Total includes completed linked quests.").foregroundStyle(.secondary)
                    }
                }
            }
            if !quest.subtasks.isEmpty {
                Section(quest.measure == .subtasks ? "Subtasks" : "Milestones") {
                    ForEach(quest.subtasks) { subtask in
                        let checked = record?.checked.contains(subtask.id) == true
                        Button {
                            _ = model.changeQuests { try $0.toggle(subtask.id, for: quest.id) }
                        } label: {
                            Label(subtask.title, systemImage: checked ? "checkmark.circle.fill" : "circle")
                        }
                        .accessibilityAddTraits(checked ? .isSelected : [])
                        .disabled(!editable)
                    }
                }
            }
            if let project = book.project(for: quest) {
                Section("Project") {
                    LabeledContent("Project", value: project.name)
                    let blocked = book.unmetPrerequisites(quest, on: day)
                    if status == .open && !blocked.isEmpty {
                        Text("Complete prerequisites first").font(.headline)
                        ForEach(blocked) { prerequisite in Text(prerequisite.title) }
                    }
                    if let estimate = quest.estimatedMinutes, estimate > 0 {
                        LabeledContent("Estimated time", value: "\(estimate) min")
                    }
                }
            }
            if !quest.notes.isEmpty { Section("Notes") { Text(quest.notes) } }
            if let parent = book.quests.first(where: { $0.id == quest.parentID }) {
                Section("Parent goal") {
                    NavigationLink(parent.title) { QuestDetail(model: model, id: parent.id) }
                }
            }
            Section {
                if status == .open {
                    Button("Complete task", systemImage: "checkmark.circle") { update(.complete) }
                        .disabled(!editable || !book.ready(quest, on: day))
                    if quest.period == .daily {
                        Button("Skip today") { update(.skipped) }.disabled(!editable)
                        Button("Excuse today") { update(.excused) }.disabled(!editable)
                    }
                } else {
                    Button("Reopen task") { update(.open) }.disabled(!active)
                }
                if quest.period == .daily {
                    if editable {
                        Button("Continue tomorrow", systemImage: "arrow.forward") {
                            if let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: .now) {
                                _ = model.changeQuests {
                                    try $0.moveTask(quest.id, from: day, to: QuestDay(tomorrow), reason: .continueWork)
                                }
                            }
                        }
                        Button("Continue on another date") {
                            moving = QuestMoveDraft(quest: quest, source: day, reason: .continueWork)
                        }
                        Button("Reschedule", systemImage: "calendar") {
                            moving = QuestMoveDraft(quest: quest, source: day, reason: .reschedule)
                        }
                    }
                    Button("Repeat tomorrow", systemImage: "repeat") {
                        if let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: .now) {
                            _ = model.changeQuests { _ = try $0.repeatTask(quest.id, on: QuestDay(tomorrow)) }
                        }
                    }
                    Button("Repeat on another date", systemImage: "calendar") { repeating = true }
                    Button("Save as template", systemImage: "bookmark") {
                        _ = model.changeQuests { _ = try $0.saveTemplate(for: quest.id) }
                    }
                }
                if (quest.period == .weekly || quest.period == .monthly) && status == .open {
                    let weekly = quest.period == .weekly
                    Button(weekly ? "Carry to next week" : "Carry to another month", systemImage: "calendar.badge.plus") {
                        var carried = quest
                        let calendar = QuestDay.calendar
                        if let base = quest.deadline?.date(),
                           let next = calendar.date(byAdding: weekly ? .weekOfYear : .month, value: 1, to: base) {
                            carried.deadline = max(QuestDay(next), day)
                        }
                        draft = carried
                    }
                }
            }
            Section {
                Button("Delete task", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            } footer: {
                Text(TaskDeletionCopy.message)
            }
        }
        .confirmationDialog("Delete \u{201C}\(quest.title)\u{201D}?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete task", role: .destructive) {
                if model.deleteTask(quest) { dismiss() }
            }
        }
        .navigationTitle(quest.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Edit task") { draft = quest } }
        .fullScreenCover(isPresented: $focusing) { TaskFocusScreen(model: model, taskID: id) }
        .sheet(item: $moving) { TaskMoveEditor(model: model, draft: $0) }
        .sheet(isPresented: $repeating) { RepeatQuestEditor(model: model, quest: quest) }
        .sheet(isPresented: $showingAmount) {
            NavigationStack {
                Form {
                    TextField("Manual progress", value: $amount, format: .number)
                        .keyboardType(.decimalPad)
                }
                .navigationTitle("Set progress")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingAmount = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            if model.changeQuests({ try $0.setAmount(amount, for: quest.id) }) {
                                showingAmount = false
                            }
                        }
                    }
                }
            }
        }
    }

    private func update(_ status: QuestStatus) {
        _ = model.changeQuests { try $0.setStatus(status, for: id) }
    }
}

private struct QuestHistory: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        List {
            let book = model.profile.questBook
            let moves = book.quests.flatMap { quest in (quest.occurrenceMoves ?? []).map { (quest.title, $0) } }
            if !moves.isEmpty {
                Section("Moved tasks") {
                    ForEach(moves.sorted { $0.1.changed > $1.1.changed }.map { MovedHistoryRow(title: $0.0, move: $0.1) }) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.title)
                            Text("\(row.move.reason.title) from \(row.move.from.widgetKey) to \(row.move.to.widgetKey)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if book.events.isEmpty && moves.isEmpty {
                Text("Task completions and status changes will appear here.").foregroundStyle(.secondary)
            }
            ForEach(Array(book.events.reversed())) { event in
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                    Text(event.status == .open ? "Reopened" : event.status.rawValue.capitalized)
                        .foregroundStyle(.secondary)
                    if let day = event.occurrence?.date() {
                        Text(day, format: .dateTime.year().month().day()).font(.caption)
                    } else {
                        Text(event.updated, format: .dateTime.year().month().day()).font(.caption)
                    }
                }
            }
        }
        .navigationTitle("Task history")
    }
}

private struct MovedHistoryRow: Identifiable {
    let title: String
    let move: QuestMove
    var id: UUID { move.id }
}

enum TaskShortcut: Hashable, Identifiable {
    case inbox, calendar, projects, routines
    var id: Self { self }
}
