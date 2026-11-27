import SwiftUI

struct StudyScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var plan = StudyPlan()
    @State private var customMinutes = false
    @State private var confirmation: StudyConfirmation?
    @State private var activeNotes = ""
    @State private var editingNotes = false
    @State private var focusedTask: TaskFocusSelection?

    private var book: StudyBook { model.profile.study }

    var body: some View {
        List {
            if let timer = book.active {
                timerSection(timer)
                if let task = timer.plan.taskFocus {
                    Button("Open Focus Mode: " + task.title, systemImage: "timer") { focusedTask = TaskFocusSelection(id: task.taskID) }
                }
            } else {
                configuration
            }
            if let message = model.activityMessage { Text(message).foregroundStyle(.secondary) }
            Section("Study log") {
                NavigationLink("Session history") { StudyHistoryScreen(model: model) }
                NavigationLink("Analytics") { StudyAnalyticsScreen(model: model) }
                NavigationLink("Log a session manually") { ManualStudyScreen(model: model) }
            }
            Section {
                NavigationLink("Subjects and goals") { StudyGoalsScreen(model: model) }
                Toggle("Timer completion alerts", isOn: Binding(
                    get: { book.settings.notifications },
                    set: { enabled in Task { await model.setStudyNotifications(enabled) } }
                ))
            }
        }
        .navigationTitle("Study")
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

    private var configuration: some View {
        Section("Focus session") {
            Picker("Mode", selection: $plan.mode) {
                ForEach(StudyMode.allCases) { Text($0.title).tag($0) }
            }
            if plan.mode != .stopwatch {
                Picker("Duration", selection: $customMinutes) {
                    Text("Preset").tag(false)
                    Text("Custom").tag(true)
                }
                if customMinutes {
                    Stepper("Focus: \(plan.minutes) min", value: $plan.minutes, in: 1...1440)
                } else {
                    Picker("Minutes", selection: $plan.minutes) {
                        ForEach([25, 45, 60, 90, 120], id: \.self) { Text($0.formatted()).tag($0) }
                    }
                }
            }
            if plan.mode == .pomodoro {
                Stepper("Short break: \(plan.shortBreak) min", value: $plan.shortBreak, in: 1...180)
                Stepper("Long break: \(plan.longBreak) min", value: $plan.longBreak, in: 1...180)
                Stepper("Long break after \(plan.cycle) sessions", value: $plan.cycle, in: 1...12)
            }
            NavigationLink("Subject, skills and linked quests") {
                Form { StudyPlanFields(model: model, plan: $plan) }
                    .navigationTitle("Session setup")
            }
            Button(startTitle, systemImage: "play.fill") {
                model.changeStudy { try $0.start(plan, at: .now) }
            }
        }
        .onChange(of: customMinutes) { _, custom in
            if !custom && ![25, 45, 60, 90, 120].contains(plan.minutes) { plan.minutes = 25 }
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
        Section(timer.phase.title) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = timer.elapsed(at: context.date)
                let remaining = timer.plan.limit(for: timer.phase).map { max(0, $0 - elapsed) }
                let expired = timer.deadline.map { $0 <= context.date } ?? false
                Text(studyClock(Int(remaining.map { $0.rounded(.up) } ?? elapsed)))
                    .font(.largeTitle.monospacedDigit())
                    .accessibilityLabel("Timer")
                    .accessibilityValue(studyClock(Int(remaining.map { $0.rounded(.up) } ?? elapsed)))
                    .onChange(of: expired, initial: true) { _, expired in
                        if expired { model.reconcileFocus() }
                    }
            }
            if timer.plan.mode == .pomodoro {
                Text("\(timer.completedFocus) focus sessions completed").foregroundStyle(.secondary)
            }
            if timer.waiting {
                Button("Start \(timer.phase.title.lowercased())", systemImage: "play.fill") { act(.advance) }
            } else if timer.isPaused {
                Button("Resume", systemImage: "play.fill") { act(.resume) }
            } else {
                Button("Pause", systemImage: "pause.fill") { act(.pause) }
            }
            if timer.phase != .focus {
                Button("Skip break", systemImage: "forward.end") { act(.skipBreak) }
            }
            Button("Stop session", role: .destructive) { act(.stop) }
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
            if quests.isEmpty { Text("Create a duration quest to count this time toward a goal.").foregroundStyle(.secondary) }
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

private struct TaskFocusSelection: Identifiable { let id: UUID }
