import SwiftUI

/// Home: today's checklist first, then study, deadlines and a compact character line.
struct TodayScreen: View {
    @ObservedObject var model: ProfileModel
    let openTab: (AppTab) -> Void
    let openSettings: () -> Void
    @AppStorage("home.study") private var showStudy = true
    @AppStorage("home.deadlines") private var showDeadlines = true
    @AppStorage("home.character") private var showCharacter = true
    @AppStorage("home.planning") private var showPlanning = true
    @AppStorage("home.completed") private var showCompleted = false
    @AppStorage("home.upnext") private var showUpNext = true
    @State private var focusing: TaskFocusSelection?
    @State private var quickTitle = ""
    @State private var draft: Quest?
    @State private var moving: QuestMoveDraft?
    @FocusState private var adding: Bool
    @State private var winText = ""
    @FocusState private var loggingWin: Bool

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let day = QuestDay(now)
            let profile = model.profile
            let book = profile.questBook
            let tasks = book.agenda(book.visible(.daily, today: day), at: now)
            let open = book.ordered(tasks.filter { (book.record(for: $0, on: day)?.status ?? .open) == .open })
            let oneTime = open.filter { !$0.isEveryday }
            let everyday = open.filter(\.isEveryday)
            let oneTimeIDs = oneTime.map(\.id)
            let everydayIDs = everyday.map(\.id)
            let finished = tasks.filter { (book.record(for: $0, on: day)?.status ?? .open) != .open }
            let everydayTotal = tasks.filter(\.isEveryday).count
            List {
                progress(done: finished.filter { book.record(for: $0, on: day)?.status == .complete }.count,
                         counted: tasks.filter { book.record(for: $0, on: day)?.status != .excused }.count,
                         profile: profile, day: day, now: now)
                if showUpNext, open.count > 1, profile.study.active == nil { upNext(book: book, now: now) }
                Section {
                    ForEach(oneTime) { quest in
                        TaskCheckRow(model: model, quest: quest, day: day)
                            .taskSwipeActions(model: model, quest: quest, day: day, moving: $moving, order: oneTimeIDs)
                    }
                    .onMove { source, destination in
                        withAnimation {
                            _ = model.changeQuests { $0.moveTasks(in: oneTimeIDs, fromOffsets: source, toOffset: destination) }
                        }
                    }
                    quickAdd(day: day)
                    if !finished.isEmpty {
                        Button {
                            withAnimation { showCompleted.toggle() }
                        } label: {
                            Label(showCompleted ? "Hide completed" : "Show completed (\(finished.count))",
                                  systemImage: showCompleted ? "chevron.up" : "chevron.down")
                                .font(.subheadline)
                        }
                        if showCompleted {
                            ForEach(finished) { quest in TaskCheckRow(model: model, quest: quest, day: day) }
                        }
                    }
                } header: {
                    HStack {
                        Text("Today’s tasks")
                        Spacer()
                        if book.taskOrder != nil {
                            Menu {
                                Button("Use automatic order", systemImage: "arrow.up.arrow.down") {
                                    withAnimation { _ = model.changeQuests { $0.resetTaskOrder() } }
                                }
                            } label: {
                                Label("Your order", systemImage: "line.3.horizontal")
                            }
                            .font(.footnote).textCase(nil)
                            .accessibilityLabel("Task order options")
                        }
                        Button("All tasks") { openTab(.tasks) }.font(.footnote).textCase(nil)
                    }
                } footer: {
                    if tasks.isEmpty {
                        Text("Nothing scheduled today. Try “Gym at 6pm every Monday !high”.")
                    } else if open.count > 1 && book.taskOrder == nil {
                        Text("Hold and drag a task, or use its menu, to set your order. Use Show on widgets in a task’s menu to choose what your Home Screen and Lock Screen show.")
                    }
                }
                if !everyday.isEmpty {
                    Section {
                        ForEach(everyday) { quest in
                            TaskCheckRow(model: model, quest: quest, day: day)
                                .taskSwipeActions(model: model, quest: quest, day: day, moving: $moving, order: everydayIDs)
                        }
                        .onMove { source, destination in
                            withAnimation {
                                _ = model.changeQuests { $0.moveTasks(in: everydayIDs, fromOffsets: source, toOffset: destination) }
                            }
                        }
                    } header: {
                        HStack {
                            Text("Everyday")
                            Spacer()
                            Text("\(everydayTotal - everyday.count) of \(everydayTotal) done").font(.footnote).textCase(nil)
                        }
                    }
                }
                wins(book: book, day: day, now: now)
                weeklyGoals(book: book, day: day)
                if showStudy { StudyQuickStart(model: model, openStudy: { openTab(.study) }) }
                if showDeadlines { deadlines(book: book, day: day) }
                if showPlanning {
                    Section {
                        if book.needsWeeklyPlan(today: day),
                           (QuestBook.weekStart(of: day).distance(to: day) ?? 7) < 3 {
                            NavigationLink { WeeklyPlanningScreen(model: model) } label: {
                                Label("Plan your week", systemImage: "calendar.badge.plus").fontWeight(.semibold)
                            }
                        }
                        NavigationLink { MorningBriefing(model: model) } label: { Label("Morning briefing", systemImage: "sunrise") }
                        NavigationLink { EveningReview(model: model) } label: { Label("Evening review", systemImage: "moon") }
                    }
                }
                if showCharacter { characterSummary(profile) }
            }
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(now.formatted(.dateTime.weekday(.wide).month().day()))
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Close keyboard", systemImage: "keyboard.chevron.compact.down") {
                    adding = false
                    loggingWin = false
                }
            }
        }
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { LifeProfileMenu(model: model).labelStyle(.iconOnly) }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape", action: openSettings)
                Button("New task", systemImage: "plus") { draft = newTask() }
            }
        }
        .sheet(item: $draft) { QuestEditor(model: model, quest: $0) }
        .sheet(item: $moving) { TaskMoveEditor(model: model, draft: $0) }
        .fullScreenCover(item: $focusing) { TaskFocusScreen(model: model, taskID: $0.id) }
    }

    /// Wins noted through the day, and the way into the evening review to end the day on them.
    private func wins(book: QuestBook, day: QuestDay, now: Date) -> some View {
        let wins = book.plan(for: day).wins ?? []
        return Section {
            ForEach(wins) { win in
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(win.text)
                        Text(win.created, format: .dateTime.hour().minute()).font(.caption2).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        withAnimation { _ = model.changeQuests { $0.removeWin(win.id, on: day) } }
                    }
                }
            }
            HStack {
                TextField("Log a win", text: $winText)
                    .focused($loggingWin)
                    .submitLabel(.done)
                    .onSubmit { logWin(day: day) }
                Button("Add win", systemImage: "plus.circle.fill") { logWin(day: day) }
                    .labelStyle(.iconOnly)
                    .disabled(winText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            NavigationLink { EveningReview(model: model) } label: {
                Label("End the day", systemImage: "moon.stars")
            }
        } header: {
            Text("Today’s wins")
        } footer: {
            if wins.isEmpty { Text("Jot down wins as they happen, big or small, then end the day looking back on them.") }
        }
    }

    private func logWin(day: QuestDay) {
        let text = winText
        let saved = withAnimation { model.changeQuests { _ = $0.logWin(text, on: day) } }
        if saved { winText = "" }
    }

    /// The best next task from the priority engine, with the reasons it was chosen.
    @ViewBuilder
    private func upNext(book: QuestBook, now: Date) -> some View {
        if let pick = book.recommendations(at: now).first(where: { !$0.blocked && $0.task.period == .daily }) {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(pick.task.title).font(.headline)
                    if !pick.reasons.isEmpty {
                        Text(pick.reasons.prefix(2).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button {
                            let done = NSDecimalNumber(decimal: book.total(for: pick.task, on: QuestDay(now))).intValue
                            let minutes = pick.task.timeGoalMinutes.map { max(5, $0 - done) }
                                ?? min(120, max(5, pick.task.estimatedMinutes ?? 25))
                            if model.startTaskFocus(pick.task.id, mode: .countdown, minutes: minutes) {
                                focusing = TaskFocusSelection(id: pick.task.id)
                            }
                        } label: {
                            Label("Start focus", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                HStack {
                    Text("Up next")
                    Spacer()
                    NavigationLink("Other options") { PrioritiesScreen(model: model) }
                        .font(.footnote)
                        .textCase(nil)
                }
            }
        }
    }

    private func progress(done: Int, counted: Int, profile: Profile, day: QuestDay, now: Date) -> some View {
        let xpToday = profile.progression.ledger.filter { $0.active && $0.day == day }.reduce(0) { $0 + $1.reward.xp }
        return Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(counted == 0 ? "No tasks yet" : "\(done) of \(counted) done")
                        .font(.title3.weight(.semibold))
                    Spacer()
                    if counted > done { Text("\(counted - done) left").foregroundStyle(.secondary) }
                }
                ProgressView(value: Double(done), total: Double(max(1, counted)))
                    .tint(done == counted && counted > 0 ? .green : .accentColor)
                if xpToday > 0 {
                    Label("+\(xpToday.formatted()) XP today", systemImage: "sparkles")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }

    private func quickAdd(day: QuestDay) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            TextField("Add a task", text: $quickTitle)
                .focused($adding)
                .submitLabel(.done)
                .onSubmit { addQuickTask(day: day) }
        }
    }

    /// Quick add uses the same parser as capture, so “tomorrow” or a weekday name schedule the task.
    private func addQuickTask(day: QuestDay) {
        let text = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            adding = false
            return
        }
        let suggestion = CaptureSuggestion.parse(text)
        var task = suggestion.task(period: .daily, profile: model.profile.questBook.activeLifeProfile?.id,
                                   projects: model.profile.questBook.allProjects)
        TaskDefaults.apply(to: &task, skills: model.profile.progression.skills)
        if model.changeQuests({ try $0.save(task, today: day) }) {
            quickTitle = ""
            adding = true
        }
    }

    private func newTask() -> Quest {
        var quest = Quest()
        quest.recurrence = .once
        if let profile = model.profile.questBook.activeLifeProfile {
            quest.lifeProfileID = profile.id
            quest.recurrence = profile.defaultRecurrence
            quest.weekdays = profile.workdays
        }
        return quest
    }

    /// Weekly goals due this week, or overdue and unfinished, with one-tap completion.
    @ViewBuilder
    private func weeklyGoals(book: QuestBook, day: QuestDay) -> some View {
        let goals = book.visible(.weekly, today: day).filter { goal in
            guard !goal.paused, book.matchesLifeProfile(goal.lifeProfileID), let deadline = goal.deadline,
                  let days = day.distance(to: deadline) else { return false }
            let open = (book.record(for: goal, on: day)?.status ?? .open) == .open
            return days <= 6 && (days >= 0 || open)
        }
        if !goals.isEmpty {
            let done = goals.filter { book.record(for: $0, on: day)?.status == .complete }.count
            Section {
                ForEach(goals) { goal in
                    TaskCheckRow(model: model, quest: goal, day: day)
                }
            } header: {
                HStack {
                    Text("This week")
                    Spacer()
                    Text("\(done) of \(goals.count) done").textCase(nil)
                }
            }
        }
    }

    @ViewBuilder
    private func deadlines(book: QuestBook, day: QuestDay) -> some View {
        let items = upcomingDeadlines(book: book, day: day)
        if !items.isEmpty {
            Section("Upcoming deadlines") {
                ForEach(items.prefix(5)) { item in
                    let row = HStack {
                        Image(systemName: item.icon).foregroundStyle(item.overdue ? Color.red : Color.secondary)
                            .frame(width: 22).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                            Text(item.kind).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.dueText).font(.subheadline)
                            .foregroundStyle(item.overdue ? Color.red : Color.secondary)
                    }
                    if let id = item.questID {
                        NavigationLink { QuestDetail(model: model, id: id) } label: { row }
                    } else {
                        row
                    }
                }
            }
        }
    }

    private func characterSummary(_ profile: Profile) -> some View {
        let scale = profile.progression.settings.curveScale
        let level = profile.characterLevel
        let start = LevelCurve.threshold(level, scale: scale)
        let next = LevelCurve.threshold(level + 1, scale: scale)
        return Section {
            Button { openTab(.character) } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Image(systemName: "shield.fill").font(.system(size: 34)).foregroundStyle(.orange.gradient)
                        Text("\(level)").font(.caption.weight(.bold)).foregroundStyle(.white)
                    }
                    .frame(width: 44)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Level \(level)").font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(profile.availableGold.formatted()) gold").font(.caption).foregroundStyle(.secondary)
                            if profile.survivalEnabled {
                                Text("\(profile.progression.health) HP").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        ProgressView(value: Double(min(max(0, profile.cycleXP - start), max(1, next - start))),
                                     total: Double(max(1, next - start)))
                            .tint(.orange)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Character, level \(level)")
            .accessibilityHint("Opens the Character tab")
        }
    }
}

struct DeadlineItem: Identifiable {
    let id: UUID
    let title: String
    let kind: String
    let icon: String
    let due: QuestDay
    let days: Int
    var questID: UUID?

    var overdue: Bool { days < 0 }
    var dueText: String {
        switch days {
        case ..<(-1): "\(-days) days late"
        case -1: "1 day late"
        case 0: "Today"
        case 1: "Tomorrow"
        default: due.date()?.formatted(.dateTime.month(.abbreviated).day()) ?? "In \(days) days"
        }
    }
}

/// Unfinished monthly and yearly tasks, project deadlines and milestones within two weeks, plus anything overdue.
func upcomingDeadlines(book: QuestBook, day: QuestDay, within window: Int = 14) -> [DeadlineItem] {
    var items: [DeadlineItem] = []
    for quest in book.quests where quest.period != .daily && quest.period != .weekly && !quest.paused &&
        book.matchesLifeProfile(quest.lifeProfileID) {
        guard let deadline = quest.deadline, let days = day.distance(to: deadline), days <= window,
              book.record(for: quest, on: day)?.status != .complete else { continue }
        items.append(DeadlineItem(id: quest.id, title: quest.title, kind: quest.period.title + " goal",
                                  icon: quest.period == .yearly ? "flag.checkered" : "flag", due: deadline,
                                  days: days, questID: quest.id))
    }
    for project in book.allProjects where project.status != .archived && book.matchesLifeProfile(project.lifeProfileID) {
        if let deadline = project.deadline, let days = day.distance(to: deadline), (0...window).contains(days) {
            items.append(DeadlineItem(id: project.id, title: project.name, kind: "Project", icon: "folder",
                                      due: deadline, days: days))
        }
        for milestone in project.milestones where !milestone.done {
            if let due = milestone.due, let days = day.distance(to: due), (0...window).contains(days) {
                items.append(DeadlineItem(id: milestone.id, title: milestone.title, kind: project.name,
                                          icon: "diamond", due: due, days: days))
            }
        }
    }
    return items.sorted { $0.days == $1.days ? $0.title < $1.title : $0.days < $1.days }
}

/// One-tap study starts, recent subjects, a running timer and today's total.
struct StudyQuickStart: View {
    @ObservedObject var model: ProfileModel
    let openStudy: () -> Void

    var body: some View {
        let study = model.profile.study
        let today = QuestDay()
        let seconds = study.sessions.filter { $0.day == today }.reduce(0) { $0 + $1.seconds }
        Section {
            if let timer = study.active {
                running(timer)
            } else {
                HStack(spacing: 8) {
                    start("25 min", plan: makePlan(mode: .countdown, minutes: 25))
                    start("50 min", plan: makePlan(mode: .countdown, minutes: 50))
                    start("Stopwatch", plan: makePlan(mode: .stopwatch, minutes: 25))
                }
                .buttonStyle(.bordered)
                let recent = recentSubjects(study)
                if !recent.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(recent) { subject in
                                Button {
                                    var plan = makePlan(mode: .countdown, minutes: 25)
                                    plan.subjectID = subject.id
                                    plan.weights = study.sessions.last { $0.subjectID == subject.id }?.weights ?? [:]
                                    model.changeStudy { try $0.start(plan, at: .now) }
                                } label: {
                                    Label(subject.name, systemImage: "book").font(.subheadline)
                                }
                                .buttonStyle(.bordered)
                                .tint(.secondary)
                            }
                        }
                    }
                }
            }
            if let exam = study.nextExam() {
                let progress = study.progress(for: exam)
                Label(progress.pace == .reached ? "\(exam.name) · study goal reached"
                          : "\(exam.name) in \(progress.daysLeft) days · \(progress.minutesPerDay) min/day · \(progress.pace.title)",
                      systemImage: "graduationcap")
                    .font(.caption)
                    .foregroundStyle(progress.pace == .behind ? Color.orange : Color.secondary)
            }
        } header: {
            HStack {
                Text("Study and focus")
                Spacer()
                Text("Today \(studyClock(seconds))").textCase(nil)
            }
        } footer: {
            Button("Open Study", action: openStudy).font(.footnote)
        }
    }

    private func start(_ title: String, plan: StudyPlan) -> some View {
        Button {
            model.changeStudy { try $0.start(plan, at: .now) }
        } label: {
            Text(title).frame(maxWidth: .infinity)
        }
    }

    /// New sessions reuse the skill split from the latest timed session, so rewards follow your usual setup.
    private func makePlan(mode: StudyMode, minutes: Int) -> StudyPlan {
        var plan = StudyPlan()
        plan.mode = mode
        plan.minutes = minutes
        if let last = model.profile.study.sessions.last(where: { !$0.manual && $0.taskFocus == nil }) {
            plan.weights = last.weights
            plan.subjectID = last.subjectID
        }
        return plan
    }

    private func recentSubjects(_ study: StudyBook) -> [StudySubject] {
        var seen = Set<UUID>()
        var result: [StudySubject] = []
        for session in study.sessions.sorted(by: { $0.ended > $1.ended }) {
            guard let id = session.subjectID, seen.insert(id).inserted,
                  let subject = study.subjects.first(where: { $0.id == id }) else { continue }
            result.append(subject)
            if result.count == 3 { break }
        }
        return result
    }

    private func running(_ timer: StudyTimer) -> some View {
        let subject = timer.plan.subjectID.flatMap { id in model.profile.study.subjects.first { $0.id == id }?.name }
        let label = timer.plan.taskFocus?.title ?? subject ?? timer.plan.mode.title
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = timer.elapsed(at: context.date)
            let remaining = timer.plan.limit(for: timer.phase).map { max(0, $0 - elapsed) }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(studyClock(Int(remaining.map { $0.rounded(.up) } ?? elapsed)))
                        .font(.title.monospacedDigit().weight(.semibold))
                    Text("\(timer.phase.title) · \(label)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if timer.waiting {
                    Button("Start", systemImage: "play.fill") { model.changeStudy { $0.act(.advance, at: .now) } }
                } else if timer.isPaused {
                    Button("Resume", systemImage: "play.fill") { model.changeStudy { $0.act(.resume, at: .now) } }
                } else {
                    Button("Pause", systemImage: "pause.fill") { model.changeStudy { $0.act(.pause, at: .now) } }
                }
            }
            .buttonStyle(.borderedProminent)
            .labelStyle(.iconOnly)
        }
    }
}
