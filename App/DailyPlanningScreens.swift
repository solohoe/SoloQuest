import SwiftUI

struct MorningBriefing: View {
    @ObservedObject var model: ProfileModel
    @State private var notice: String?

    var body: some View {
        TimelineView(.everyMinute) { context in
            briefing(at: context.date)
        }
        .navigationTitle("Morning briefing")
    }

    private func briefing(at now: Date) -> some View {
        let profile = model.profile
        let book = profile.questBook
        let day = QuestDay(now)
        let plan = book.plan(for: day)
        let agenda = book.agenda(book.visible(.daily, today: day), at: now)
        let priorityTasks = plan.priorities.compactMap { id in agenda.first { $0.id == id } }
        let open = agenda.filter { (book.record(for: $0, on: day)?.status ?? .open) == .open }
        let goals = book.quests.filter {
            $0.period != .daily && !$0.paused && book.matchesLifeProfile($0.lifeProfileID) &&
                book.record(for: $0, on: day)?.status != .complete
        }.sorted { ($0.deadline ?? day) < ($1.deadline ?? day) }
        let upcoming = goals.filter { goal in
            guard let deadline = goal.deadline, let days = day.distance(to: deadline) else { return false }
            return (0...14).contains(days)
        }
        let overdue = goals.filter { ($0.deadline ?? day) < day }
        let potential = open.reduce(Reward(xp: 0, gold: 0)) { result, task in
            let reward = profile.progression.settings.reward(for: task)
            return Reward(xp: result.xp + reward.xp, gold: result.gold + reward.gold)
        }
        return List {
            Section {
                LifeProfileMenu(model: model)
                Text(now, format: .dateTime.weekday(.wide).month().day())
            }
            Section("Top three") {
                if priorityTasks.isEmpty { Text("Pin tasks from Today’s schedule.").foregroundStyle(.secondary) }
                ForEach(priorityTasks) { task in
                    NavigationLink(task.title) { QuestDetail(model: model, id: task.id) }
                }
            }
            Section("Today’s schedule") {
                if agenda.isEmpty { Text("No tasks scheduled.").foregroundStyle(.secondary) }
                ForEach(agenda) { task in
                    HStack {
                        NavigationLink {
                            QuestDetail(model: model, id: task.id)
                        } label: {
                            Label(task.title, systemImage: book.record(for: task, on: day)?.status == .complete
                                  ? "checkmark.circle.fill" : "circle")
                        }
                        Button {
                            _ = model.changeQuests { try $0.togglePriority(task.id, on: day) }
                        } label: {
                            Image(systemName: plan.priorities.contains(task.id) ? "pin.fill" : "pin")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(plan.priorities.contains(task.id) ? "Unpin \(task.title)" : "Pin \(task.title)")
                        .disabled(plan.priorities.count >= 3 && !plan.priorities.contains(task.id))
                    }
                }
            }
            if !overdue.isEmpty { goalsSection("Overdue", goals: overdue) }
            if !upcoming.isEmpty { goalsSection("Upcoming deadlines", goals: upcoming) }
            let schedule = book.calendarPlan(on: day)
            if !schedule.blocks.isEmpty {
                Section("Time blocks") {
                    ForEach(schedule.blocks) { block in
                        if let start = TimeBlock.clock(block.startMinute, on: day) {
                            LabeledContent(block.title) { Text(start, format: .dateTime.hour().minute()) }
                        }
                    }
                    NavigationLink("Open calendar") { CalendarScreen(model: model) }
                }
            }
            Section("Workload") {
                LabeledContent("Potential task rewards", value: "\(potential.xp) XP · \(potential.gold) gold")
                let timed = durationRemaining(for: open, book: book, day: day)
                if timed > 0 { LabeledContent("Remaining duration targets", value: "\(timed.formatted()) min") }
                if let remaining = workTime(book: book, now: now) {
                    LabeledContent("Unblocked work window", value: "\(remaining) min")
                }
                let target = profile.study.settings.weeklyMinutes
                if target > 0 { LabeledContent("Weekly study target", value: "\(target) min") }
            }
            let routines = book.planningLibrary.routines.filter { !$0.archived && book.matchesLifeProfile($0.lifeProfileID) }
            if !routines.isEmpty {
                Section("Apply a routine") {
                    ForEach(routines.prefix(4)) { routine in
                        Button(routine.title, systemImage: "plus") {
                            if model.changeQuests({ try $0.applyRoutine(routine.id, on: day) }) {
                                notice = "Schedule updated."
                            }
                        }
                    }
                    if let notice { Text(notice).foregroundStyle(.secondary) }
                }
            }
            Section("Quick actions") {
                NavigationLink("What to work on") { PrioritiesScreen(model: model) }
                NavigationLink("Repeat yesterday") { ScheduleCopyScreen(model: model) }
                NavigationLink("Review unfinished work") { EveningReview(model: model) }
                NavigationLink("Start focus") { StudyScreen(model: model) }
            }
            ProgressionSummary(model: model)
            ActiveDungeonSummary(model: model)
            ActiveBossSummary(profile: profile)
        }
    }

    private func durationRemaining(for tasks: [Quest], book: QuestBook, day: QuestDay) -> Decimal {
        tasks.reduce(Decimal.zero) { total, task in
            task.measure == .duration ? total + max(.zero, task.target - book.total(for: task, on: day)) : total
        }
    }

    private func goalsSection(_ title: String, goals: [Quest]) -> some View {
        Section(title) {
            ForEach(goals) { goal in
                NavigationLink {
                    QuestDetail(model: model, id: goal.id)
                } label: {
                    if let date = goal.deadline?.date() {
                        LabeledContent(goal.title) { Text(date, format: .dateTime.month().day()) }
                    } else {
                        Text(goal.title)
                    }
                }
            }
        }
    }

    private func workTime(book: QuestBook, now: Date) -> Int? {
        guard let profile = book.activeLifeProfile else { return nil }
        let calendar = QuestDay.calendar
        guard profile.workdays.contains(calendar.component(.weekday, from: now)) else { return 0 }
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return book.freeWorkMinutes(on: QuestDay(now), profile: profile, after: minute)
    }
}

struct EveningReview: View {
    @ObservedObject var model: ProfileModel
    @State private var date = Date.now
    @State private var selected: Set<UUID> = []
    @State private var reflection = ""
    @State private var pending: EveningAction?
    @State private var showingReschedule = false
    @State private var rescheduleDate = Date.now

    var body: some View {
        let day = QuestDay(date)
        let profile = model.profile
        let book = profile.questBook
        let tasks = book.reviewTasks(on: day)
        let open = tasks.filter {
            $0.isScheduled(on: day) && (book.record(for: $0, on: day)?.status ?? .open) == .open
        }
        let done = tasks.filter { book.record(for: $0, on: day)?.status == .complete }
        let moved = tasks.filter { $0.move(on: day)?.from == day }
        let totals = profile.reviewTotals(on: day)
        let activeSelection = selected.intersection(Set(open.map(\.id)))
        List {
            Section {
                LifeProfileMenu(model: model)
                DatePicker("Review date", selection: $date, in: ...Date.now, displayedComponents: .date)
            }
            Section("Wins") {
                let wins = book.plan(for: day).wins ?? []
                if wins.isEmpty { Text("No wins logged. Add them from Today’s wins on Home.").foregroundStyle(.secondary) }
                ForEach(wins) { win in Label(win.text, systemImage: "trophy.fill") }
            }
            Section("Completed") {
                if done.isEmpty { Text("No completions recorded.").foregroundStyle(.secondary) }
                ForEach(done) { task in Label(task.title, systemImage: "checkmark.circle.fill") }
            }
            Section("Unfinished") {
                if open.isEmpty { Text("No open tasks for this date.").foregroundStyle(.secondary) }
                ForEach(open) { task in
                    Toggle(book.continuesTomorrow(task, on: day) ? "\(task.title) · continues tomorrow" : task.title, isOn: Binding(
                        get: { selected.contains(task.id) },
                        set: { if $0 { selected.insert(task.id) } else { selected.remove(task.id) } }
                    ))
                }
                if !open.isEmpty {
                    Button("Select all unfinished") { selected = Set(open.map(\.id)) }
                }
                if !activeSelection.isEmpty { decisions }
                ForEach(moved) { task in
                    if let to = task.move(on: day)?.to.date() {
                        LabeledContent(task.title) { Text(to, format: .dateTime.month().day()) }
                    }
                }
            }
            Section("Progress across all profiles") {
                LabeledContent("Total focus time", value: studyClock(totals.focusSeconds))
                LabeledContent("Study time", value: studyClock(totals.studySeconds))
                LabeledContent("XP earned", value: totals.xp.formatted())
                LabeledContent("Gold earned", value: totals.gold.formatted())
                LabeledContent("Skill levels gained", value: totals.skillLevels.formatted())
                if profile.survivalEnabled {
                    LabeledContent("Current character health", value: "\(profile.progression.health) / 100")
                }
            }
            ActiveDungeonSummary(model: model)
            ActiveBossSummary(profile: profile)
            DayRecordSummary(model: model, day: day)
            tomorrowPreview(book, day: day)
            Section("Reflection") {
                TextField("Optional reflection", text: $reflection, axis: .vertical)
                Button("Save reflection") {
                    _ = model.changeQuests { $0.saveReflection(reflection, on: day) }
                }
                .disabled(reflection == book.plan(for: day).reflection)
            }
        }
        .navigationTitle("Evening review")
        .onAppear { loadReflection(book, day: day) }
        .onChange(of: day) { _, value in loadReflection(book, day: value) }
        .onChange(of: book.activeLifeProfile?.id) { _, _ in loadReflection(book, day: day) }
        .confirmationDialog(pending?.title ?? "", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), titleVisibility: .visible, presenting: pending) { action in
            Button("Apply to \(activeSelection.count) selected tasks") {
                apply(action.decision, to: activeSelection, on: day)
            }
        }
        .sheet(isPresented: $showingReschedule) {
            NavigationStack {
                Form {
                    DatePicker("New date", selection: $rescheduleDate,
                               in: QuestDay.calendar.startOfDay(for: .now)..., displayedComponents: .date)
                    Button("Reschedule \(activeSelection.count) selected tasks") {
                        if apply(.reschedule(QuestDay(rescheduleDate)), to: activeSelection, on: day) {
                            showingReschedule = false
                        }
                    }
                }
                .navigationTitle("Reschedule tasks")
                .toolbar { Button("Cancel") { showingReschedule = false } }
            }
        }
    }

    private var decisions: some View {
        Menu("Apply decision") {
            Button("Continue tomorrow") { pending = EveningAction(title: "Continue tomorrow?", decision: .tomorrow) }
            Button("Continue on next eligible day") {
                pending = EveningAction(title: "Continue on the next eligible day?", decision: .nextScheduled)
            }
            Button("Repeat on next scheduled day") {
                pending = EveningAction(title: "Keep the next occurrence fresh?", decision: .repeatScheduled)
            }
            Button("Reschedule") { showingReschedule = true }
            Button("Excuse") { pending = EveningAction(title: "Excuse the selected tasks?", decision: .excuse) }
            Button("Leave incomplete") { selected = [] }
        }
    }

    private func tomorrowPreview(_ book: QuestBook, day: QuestDay) -> some View {
        let calendar = QuestDay.calendar
        let next = day.date(in: calendar).flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
        let blocks = next.map { book.calendarPlan(on: QuestDay($0)).blocks } ?? []
        let tasks = next.map { date in
            book.visible(.daily, today: QuestDay(date)).filter { book.matchesLifeProfile($0.lifeProfileID) }
        } ?? []
        return Section(day == QuestDay() ? "Tomorrow" : "Next day") {
            if tasks.isEmpty && blocks.isEmpty { Text("No tasks or blocks scheduled.").foregroundStyle(.secondary) }
            ForEach(blocks) { block in
                if let next, let time = TimeBlock.clock(block.startMinute, on: QuestDay(next)) {
                    LabeledContent(block.title) { Text(time, format: .dateTime.hour().minute()) }
                }
            }
            ForEach(tasks) { Text($0.title) }
        }
    }

    private func loadReflection(_ book: QuestBook, day: QuestDay) {
        selected = []
        reflection = book.plan(for: day).reflection
    }

    @discardableResult
    private func apply(_ decision: ReviewDecision, to ids: Set<UUID>, on day: QuestDay) -> Bool {
        guard !ids.isEmpty else { return false }
        if model.changeQuests({ try $0.applyReview(decision, to: ids, on: day) }) {
            selected = []
            return true
        }
        return false
    }
}

private struct EveningAction {
    let title: String
    let decision: ReviewDecision
}
