import SwiftUI

struct QuestScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var period: QuestPeriod = .daily
    @State private var showAll = false
    @State private var repeatQuest: Quest?
    @State private var capturing = false
    @State private var moving: QuestMoveDraft?
    @State private var draft: Quest?

    var body: some View {
        TimelineView(.everyMinute) { context in
            list(now: context.date)
        }
        .navigationTitle("Quests")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New quest", systemImage: "plus") {
                    var quest = Quest()
                    quest.period = period
                    if let profile = model.profile.questBook.activeLifeProfile {
                        quest.lifeProfileID = profile.id
                        quest.recurrence = profile.defaultRecurrence
                        quest.weekdays = profile.workdays
                    }
                    if period != .daily {
                        let component: Calendar.Component = period == .monthly ? .month : .year
                        if let end = QuestDay.calendar.dateInterval(of: component, for: .now)?.end,
                           let last = QuestDay.calendar.date(byAdding: .day, value: -1, to: end) {
                            quest.deadline = QuestDay(last)
                        }
                    }
                    draft = quest
                }
            }
        }
        .sheet(isPresented: $capturing) { CaptureScreen(model: model) }
        .sheet(item: $draft) { quest in
            QuestEditor(model: model, quest: quest)
        }
        .sheet(item: $repeatQuest) { RepeatQuestEditor(model: model, quest: $0) }
        .sheet(item: $moving) { TaskMoveEditor(model: model, draft: $0) }
    }

    private func continueTomorrow(_ quest: Quest, now: Date) {
        guard let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: now) else { return }
        _ = model.changeQuests {
            try $0.moveTask(quest.id, from: QuestDay(now), to: QuestDay(tomorrow), reason: .continueWork)
        }
    }

    private func repeatTomorrow(_ quest: Quest, now: Date) {
        guard let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: now) else { return }
        _ = model.changeQuests { _ = try $0.repeatTask(quest.id, on: QuestDay(tomorrow), today: QuestDay(now)) }
    }

    private func canMove(_ quest: Quest, book: QuestBook, on day: QuestDay) -> Bool {
        quest.period == .daily && quest.isScheduled(on: day) &&
            (book.record(for: quest, on: day)?.status ?? .open) == .open
    }

    private var periodPicker: some View {
        Picker("Quest period", selection: $period) {
            ForEach(QuestPeriod.allCases) { Text($0.title).tag($0) }
        }
    }

    private func list(now: Date) -> some View {
        let day = QuestDay(now)
        let book = model.profile.questBook
        let source = showAll ? book.quests.filter { $0.period == period } : book.visible(period, today: day)
        let quests = book.agenda(source, at: now, showHidden: showAll)
        return List {
            Section {
                LifeProfileMenu(model: model)
                if dynamicTypeSize.isAccessibilitySize {
                    periodPicker.pickerStyle(.menu)
                } else {
                    periodPicker.pickerStyle(.segmented)
                }
                if period == .daily {
                    Toggle("Show paused and unscheduled quests", isOn: $showAll)
                }
            }
            Section {
                if quests.isEmpty {
                    Text(period == .daily && !showAll ? "No quests scheduled today." : "No quests yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(quests) { quest in
                    NavigationLink {
                        QuestDetail(model: model, id: quest.id)
                    } label: {
                        QuestRow(quest: quest, book: book, day: day)
                    }
                    .contextMenu {
                        if canMove(quest, book: book, on: day) {
                            Button("Continue tomorrow", systemImage: "arrow.forward") { continueTomorrow(quest, now: now) }
                            Button("Continue on another date") {
                                moving = QuestMoveDraft(quest: quest, source: day, reason: .continueWork)
                            }
                            Button("Reschedule", systemImage: "calendar") {
                                moving = QuestMoveDraft(quest: quest, source: day, reason: .reschedule)
                            }
                        }
                        if quest.period == .daily {
                            Button("Repeat tomorrow", systemImage: "repeat") { repeatTomorrow(quest, now: now) }
                            Button("Repeat on another date", systemImage: "calendar") { repeatQuest = quest }
                            Button("Save as template", systemImage: "bookmark") {
                                _ = model.changeQuests { _ = try $0.saveTemplate(for: quest.id) }
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if canMove(quest, book: book, on: day) {
                            Button("Continue", systemImage: "arrow.forward") { continueTomorrow(quest, now: now) }
                                .tint(.indigo)
                        }
                        if quest.period == .daily {
                            Button("Repeat tomorrow", systemImage: "repeat") { repeatTomorrow(quest, now: now) }
                                .tint(.blue)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if quest.isScheduled(on: day) {
                            let status = book.record(for: quest, on: day)?.status ?? .open
                            if status != .open || book.ready(quest, on: day) {
                                Button(status == .open ? "Complete" : "Reopen") {
                                    _ = model.changeQuests {
                                        try $0.setStatus(status == .open ? .complete : .open, for: quest.id)
                                    }
                                }
                                .tint(.accentColor)
                            }
                        }
                    }
                }
                .onMove { offsets, destination in
                    var order = quests.map(\.id)
                    order.move(fromOffsets: offsets, toOffset: destination)
                    _ = model.changeQuests { $0.reorder(order) }
                }
            } header: {
                Text(period == .daily && !showAll ? "Today" : "\(period.title) quests")
            }
            Button("Quick capture", systemImage: "tray.and.arrow.down") { capturing = true }
            NavigationLink("Inbox") { InboxScreen(model: model) }
            NavigationLink("What to work on") { PrioritiesScreen(model: model) }
            NavigationLink("Search") { WorkspaceSearchScreen(model: model) }
            NavigationLink("Projects") { ProjectScreen(model: model) }
            NavigationLink("Life profiles") { LifeProfileScreen(model: model) }
            NavigationLink("Routines and templates") { PlanningLibraryScreen(model: model) }
            NavigationLink("Copy a day or week") { ScheduleCopyScreen(model: model) }
            NavigationLink("Unfinished task settings") { UnfinishedTaskSettings(model: model) }
            NavigationLink("Calendar") { CalendarScreen(model: model) }
            NavigationLink("Upcoming schedule") { UpcomingQuestSchedule(model: model) }
            NavigationLink("Quest history") { QuestHistory(model: model) }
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

struct TodayQuestSummary: View {
    @ObservedObject var model: ProfileModel
    let now: Date

    var body: some View {
        let book = model.profile.questBook
        let day = QuestDay(now)
        let scheduled = book.agenda(book.visible(.daily, today: day), at: now)
        let counted = scheduled.filter { book.record(for: $0, on: day)?.status != .excused }
        let completed = counted.filter { book.record(for: $0, on: day)?.status == .complete }.count

        Section("Daily quests") {
            if !counted.isEmpty {
                ProgressView(value: Double(completed), total: Double(counted.count)) {
                    Text("\(completed) of \(counted.count) complete")
                }
            }
            ForEach(scheduled.prefix(4)) { quest in
                NavigationLink {
                    QuestDetail(model: model, id: quest.id)
                } label: {
                    QuestRow(quest: quest, book: book, day: day)
                }
            }
            NavigationLink("View quests") { QuestScreen(model: model) }
        }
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
                if !quest.details.isEmpty { Text(quest.details) }
                if !quest.category.isEmpty { LabeledContent("Category", value: quest.category) }
                if let due = quest.deadline?.date(), quest.period != .daily {
                    LabeledContent("Deadline") { Text(due, format: .dateTime.year().month().day()) }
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
                    Button("Complete quest", systemImage: "checkmark.circle") { update(.complete) }
                        .disabled(!editable || !book.ready(quest, on: day))
                    if quest.period == .daily {
                        Button("Skip today") { update(.skipped) }.disabled(!editable)
                        Button("Excuse today") { update(.excused) }.disabled(!editable)
                    }
                } else {
                    Button("Reopen quest") { update(.open) }.disabled(!active)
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
                if quest.period == .monthly && status == .open {
                    Button("Carry to another month", systemImage: "calendar.badge.plus") {
                        var carried = quest
                        let calendar = QuestDay.calendar
                        if let base = quest.deadline?.date(),
                           let next = calendar.date(byAdding: .month, value: 1, to: base) {
                            carried.deadline = max(QuestDay(next), day)
                        }
                        draft = carried
                    }
                }
            }
        }
        .navigationTitle(quest.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Edit quest") { draft = quest } }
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
                Text("Quest completions and status changes will appear here.").foregroundStyle(.secondary)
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
        .navigationTitle("Quest history")
    }
}

private struct MovedHistoryRow: Identifiable {
    let title: String
    let move: QuestMove
    var id: UUID { move.id }
}
