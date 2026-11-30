import SwiftUI

struct StudyScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var plan = StudyPlan()
    @State private var prepared = false
    @State private var customMinutes = false
    @State private var confirmation: StudyConfirmation?
    @State private var activeNotes = ""
    @State private var editingNotes = false
    @State private var focusedTask: TaskFocusSelection?
    @State private var editingExam: StudyExam?

    private var book: StudyBook { model.profile.study }
    private static let presets = [15, 25, 45, 60, 90]

    var body: some View {
        List {
            totals
            if let timer = book.active {
                timerSection(timer)
                if let task = timer.plan.taskFocus {
                    Button("Open Focus Mode: " + task.title, systemImage: "timer") { focusedTask = TaskFocusSelection(id: task.taskID) }
                }
            } else {
                configuration
            }
            if let message = model.activityMessage { Text(message).font(.footnote).foregroundStyle(.secondary) }
            ExamsSection(model: model, editing: $editingExam)
            goals
            Section("History and insights") {
                NavigationLink { StudyHistoryScreen(model: model) } label: { Label("Session history", systemImage: "clock") }
                NavigationLink { StudyAnalyticsScreen(model: model) } label: { Label("Analytics", systemImage: "chart.bar") }
                NavigationLink { ManualStudyScreen(model: model) } label: { Label("Log a session manually", systemImage: "square.and.pencil") }
            }
            Section {
                NavigationLink { StudyGoalsScreen(model: model) } label: { Label("Subjects, goals and rewards", systemImage: "target") }
                Toggle(isOn: Binding(
                    get: { book.settings.notifications },
                    set: { enabled in Task { await model.setStudyNotifications(enabled) } }
                )) { Label("Timer completion alerts", systemImage: "bell") }
            }
        }
        .navigationTitle("Study")
        .onAppear(perform: prepare)
        .sheet(item: $editingExam) { ExamEditor(model: model, exam: $0) }
        .fullScreenCover(item: $focusedTask) { task in
            TaskFocusScreen(model: model, taskID: task.id)
        }
        .confirmationDialog(confirmation?.title ?? "", isPresented: Binding(
            get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }
        ), titleVisibility: .visible, presenting: confirmation) { decision in
            Button(decision.button, role: .destructive) { act(decision.action) }
        }
        .alert("Session notes", isPresented: $editingNotes) {
            TextField("Notes", text: $activeNotes)
            Button("Save") { model.changeStudy { $0.active?.plan.notes = activeNotes } }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Starts from the last timed study session, so a repeat session is one tap.
    private func prepare() {
        guard !prepared else { return }
        prepared = true
        guard let last = book.sessions.last(where: { !$0.manual && $0.taskFocus == nil }) else { return }
        plan.mode = last.mode ?? .countdown
        plan.subjectID = book.subjects.contains { $0.id == last.subjectID } ? last.subjectID : nil
        plan.weights = last.weights
        if plan.mode != .stopwatch, last.seconds >= 60 {
            let minutes = Int((Double(last.seconds) / 60).rounded())
            plan.minutes = Self.presets.min { abs($0 - minutes) < abs($1 - minutes) } ?? 25
        }
    }

    private var totals: some View {
        let calendar = QuestDay.calendar
        let today = QuestDay()
        let week = calendar.dateInterval(of: .weekOfYear, for: .now)
        let todaySeconds = book.sessions.filter { $0.day == today }.reduce(0) { $0 + $1.seconds }
        let weekSeconds = book.sessions.filter { session in
            guard let week, let date = session.day.date() else { return false }
            return week.contains(date)
        }.reduce(0) { $0 + $1.seconds }
        let goal = book.settings.weeklyMinutes
        return Section {
            HStack {
                stat("Today", studyClock(todaySeconds))
                Divider()
                stat("This week", studyClock(weekSeconds))
            }
            if goal > 0 {
                ProgressView(value: Double(min(weekSeconds / 60, goal)), total: Double(goal)) {
                    Text("Weekly goal · \(weekSeconds / 60) of \(goal) min").font(.caption)
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.monospacedDigit().weight(.semibold))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var configuration: some View {
        Section("New session") {
            Picker("Mode", selection: $plan.mode) {
                ForEach(StudyMode.allCases) { Text($0 == .countdown ? "Timer" : $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if plan.mode != .stopwatch {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.presets, id: \.self) { minutes in
                            Button("\(minutes) min") {
                                plan.minutes = minutes
                                customMinutes = false
                            }
                            .buttonStyle(.bordered)
                            .tint(plan.minutes == minutes && !customMinutes ? .accentColor : .secondary)
                        }
                        Button("Custom") { customMinutes = true }
                            .buttonStyle(.bordered)
                            .tint(customMinutes ? .accentColor : .secondary)
                    }
                }
                if customMinutes {
                    Stepper("Focus: \(plan.minutes) min", value: $plan.minutes, in: 1...1440)
                }
            }
            if plan.mode == .pomodoro {
                DisclosureGroup("Breaks") {
                    Stepper("Short break: \(plan.shortBreak) min", value: $plan.shortBreak, in: 1...180)
                    Stepper("Long break: \(plan.longBreak) min", value: $plan.longBreak, in: 1...180)
                    Stepper("Long break after \(plan.cycle) sessions", value: $plan.cycle, in: 1...12)
                }
            }
            if !book.subjects.isEmpty {
                Picker("Subject", selection: $plan.subjectID) {
                    Text("None").tag(UUID?.none)
                    ForEach(book.subjects) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            NavigationLink("Skills, linked goals and notes") {
                Form { StudyPlanFields(model: model, plan: $plan) }
                    .navigationTitle("Session setup")
            }
            Button {
                model.changeStudy { try $0.start(plan, at: .now) }
            } label: {
                Label(startTitle, systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
    }

    @ViewBuilder
    private var goals: some View {
        let targets = book.subjects.filter { $0.weeklyMinutes > 0 }
        if !targets.isEmpty {
            let week = QuestDay.calendar.dateInterval(of: .weekOfYear, for: .now)
            Section("Subject goals this week") {
                ForEach(targets) { subject in
                    let minutes = book.sessions.filter { session in
                        guard session.subjectID == subject.id, let week, let date = session.day.date() else { return false }
                        return week.contains(date)
                    }.reduce(0) { $0 + $1.seconds } / 60
                    ProgressView(value: Double(min(minutes, subject.weeklyMinutes)), total: Double(subject.weeklyMinutes)) {
                        LabeledContent(subject.name, value: "\(minutes) of \(subject.weeklyMinutes) min")
                    }
                }
            }
        }
    }

    private var startTitle: String {
        switch plan.mode {
        case .countdown: "Start \(plan.minutes)-minute focus"
        case .stopwatch: "Start stopwatch"
        case .pomodoro: "Start Pomodoro"
        }
    }

    private func timerSection(_ timer: StudyTimer) -> some View {
        let subject = timer.plan.subjectID.flatMap { id in book.subjects.first { $0.id == id }?.name }
        return Section {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = timer.elapsed(at: context.date)
                let remaining = timer.plan.limit(for: timer.phase).map { max(0, $0 - elapsed) }
                let expired = timer.deadline.map { $0 <= context.date } ?? false
                VStack(spacing: 4) {
                    Text([timer.phase.title, subject].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(studyClock(Int(remaining.map { $0.rounded(.up) } ?? elapsed)))
                        .font(.system(size: 72, weight: .light, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .accessibilityLabel("Timer")
                        .accessibilityValue(studyClock(Int(remaining.map { $0.rounded(.up) } ?? elapsed)))
                    if timer.plan.mode == .pomodoro {
                        Text("\(timer.completedFocus) focus sessions completed").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .onChange(of: expired, initial: true) { _, expired in
                    if expired { model.reconcileFocus() }
                }
            }
            HStack(spacing: 12) {
                if timer.waiting {
                    Button { act(.advance) } label: {
                        Label("Start \(timer.phase.title.lowercased())", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else if timer.isPaused {
                    Button { act(.resume) } label: { Label("Resume", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { act(.pause) } label: { Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                }
                Button(role: .destructive) { act(.stop) } label: {
                    Label("Stop session", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            if timer.phase != .focus {
                Button("Skip break", systemImage: "forward.end") { act(.skipBreak) }
            }
            Menu("Session options") {
                Button("Edit notes") {
                    activeNotes = timer.plan.notes
                    editingNotes = true
                }
                Button("Restart phase") { confirmation = .restart }
                Button("Cancel session", role: .destructive) { confirmation = .cancel }
            }
        }
    }

    private func act(_ action: StudyAction) {
        model.changeStudy { $0.act(action, at: .now) }
    }
}

private enum StudyConfirmation {
    case restart, cancel
    var title: String { self == .restart ? "Restart this phase?" : "Discard this phase?" }
    var button: String { self == .restart ? "Restart" : "Discard" }
    var action: StudyAction { self == .restart ? .restart : .cancel }
}

struct StudyPlanFields: View {
    @ObservedObject var model: ProfileModel
    @Binding var plan: StudyPlan

    var body: some View {
        Section("Subject") {
            Picker("Subject", selection: $plan.subjectID) {
                Text("None").tag(UUID?.none)
                ForEach(model.profile.study.subjects) { Text($0.name).tag(Optional($0.id)) }
            }
            NavigationLink("Manage subjects") { StudyGoalsScreen(model: model) }
        }
        Section("Skill XP") {
            let skills = model.profile.progression.skills.filter { !$0.archived }
            if skills.isEmpty { Text("Create a skill in the Skills tab to assign XP.").foregroundStyle(.secondary) }
            ForEach(skills) { skill in
                let weight = plan.weights[skill.id] ?? 0
                Stepper("\(skill.name): \(weight)%", value: Binding(
                    get: { plan.weights[skill.id] ?? 0 },
                    set: { value in plan.weights[skill.id] = value == 0 ? nil : value }
                ), in: 0...100, step: 5)
            }
            if !plan.weights.isEmpty {
                Text("\(plan.weights.values.reduce(0, +))% of 100% allocated").foregroundStyle(.secondary)
            }
        }
        Section("Linked duration goals") {
            let quests = model.profile.questBook.quests.filter { $0.measure == .duration && !$0.paused }
            if quests.isEmpty { Text("Create a duration task to count this time toward a goal.").foregroundStyle(.secondary) }
            ForEach(quests) { quest in
                Toggle("\(quest.title) · \(quest.period.title)", isOn: Binding(
                    get: { plan.quests.contains(quest.id) },
                    set: { linked in
                        if linked { plan.quests.insert(quest.id) }
                        else { plan.quests.remove(quest.id) }
                    }
                ))
            }
        }
        if !model.profile.game.bosses.isEmpty {
            Section("Boss battle") {
                Picker("Linked boss", selection: $plan.bossID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.profile.game.bosses) { Text($0.name).tag(Optional($0.id)) }
                }
            }
        }
        Section("Notes") { TextField("Session notes", text: $plan.notes, axis: .vertical) }
    }
}

func studyClock(_ seconds: Int) -> String {
    let seconds = max(0, seconds)
    if seconds >= 3600 {
        return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

struct TaskFocusSelection: Identifiable { let id: UUID }
