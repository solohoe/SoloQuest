import SwiftUI

struct TaskFocusScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var taskID: UUID
    @State private var originalDay: QuestDay
    @State private var mode: StudyMode = .countdown
    @State private var minutes: Int
    @State private var notes = ""
    @State private var editingNote = false
    @State private var switching = false
    @State private var replacement: UUID?
    @State private var confirmingCompletion = false

    init(model: ProfileModel, taskID: UUID) {
        self.model = model
        _taskID = State(initialValue: taskID)
        let activity = model.profile.study.active
        let context = activity?.plan.taskFocus
        _originalDay = State(initialValue: context?.taskID == taskID ? context?.occurrence ?? QuestDay() : QuestDay())
        let task = model.profile.questBook.quests.first(where: { $0.id == taskID })
        let estimate = task?.estimatedMinutes ?? 0
        _minutes = State(initialValue: estimate > 0 ? min(1440, estimate) : 25)
    }

    private var task: Quest? { model.profile.questBook.quests.first { $0.id == taskID } }
    private var timer: StudyTimer? {
        guard let timer = model.profile.study.active, timer.plan.taskFocus?.taskID == taskID else { return nil }
        return timer
    }

    var body: some View {
        NavigationStack {
            if let task {
                focusContents(task)
                    .navigationTitle("Focus mode")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                        ToolbarItem(placement: .primaryAction) {
                            Button("Switch task") { switching = true }
                        }
                    }
            } else {
                ContentUnavailableView("Task unavailable", systemImage: "timer")
                    .toolbar { Button("Close") { dismiss() } }
            }
        }
        .sheet(isPresented: $switching) { switcher }
        .alert("Session note", isPresented: $editingNote) {
            TextField("Note", text: $notes)
            Button("Save") {
                _ = model.changeStudy { book in
                    guard book.active?.plan.taskFocus?.taskID == taskID else { throw StudyError.active }
                    book.active?.plan.notes = String(notes.prefix(8_000))
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Complete this task?", isPresented: $confirmingCompletion) {
            Button("Complete task") {
                if model.finishFocusedTask(taskID, on: originalDay) { dismiss() }
            }
        } message: {
            Text("Any running focus time for this task will be saved.")
        }
    }

    private func focusContents(_ task: Quest) -> some View {
        let profile = model.profile
        let book = profile.questBook
        let day = task.creditDay(from: timer?.plan.taskFocus?.occurrence ?? originalDay)
        let record = book.record(for: task, on: day)
        let enabled = task.isScheduled(on: day) && (record?.status ?? .open) == .open
        return List {
            Section {
                Text(task.title).font(.title2.weight(.semibold))
                PixelPortrait(appearance: profile.game.appearance, gear: profile.equippedGear,
                              pose: timer?.phase == .focus ? .studying : .idle)
                    .frame(maxHeight: 145)
                let skills = profile.progression.skills.filter { (task.skillWeights?[$0.id] ?? 0) > 0 }
                if !skills.isEmpty { Text(skills.map(\.name).joined(separator: ", ")).foregroundStyle(.secondary) }
                let reward = profile.progression.settings.reward(for: task)
                LabeledContent("Quest reward", value: "\(reward.xp) XP")
            }
            Section("Timer") {
                if let timer {
                    activeControls(timer)
                } else if profile.study.active != nil {
                    Text("A different session is active. Finish it in Study before starting here.")
                        .foregroundStyle(.secondary)
                } else {
                    configuration
                }
                if let message = model.activityMessage { Text(message).foregroundStyle(.secondary) }
                if let problem = model.problem {
                    Text(problem).foregroundStyle(.secondary)
                    Button("Dismiss message") { model.problem = nil }
                }
            }
            if !task.subtasks.isEmpty {
                Section("Subtasks") {
                    ForEach(task.subtasks) { subtask in
                        let checked = record?.checked.contains(subtask.id) == true
                        Button {
                            _ = model.changeQuests { try $0.toggle(subtask.id, for: task.id, dayOverride: day) }
                        } label: {
                            Label(subtask.title, systemImage: checked ? "checkmark.circle.fill" : "circle")
                        }
                        .accessibilityValue(checked ? "Checked" : "Unchecked")
                        .disabled(!enabled)
                    }
                }
            }
            Section {
                let tracked = profile.study.trackedSeconds(for: task.id)
                if let estimate = task.estimatedMinutes, estimate > 0 {
                    LabeledContent("Estimate", value: "\(estimate) min")
                }
                LabeledContent("Tracked time", value: studyClock(tracked))
                if enabled {
                    Button("Complete task", systemImage: "checkmark.circle") { confirmingCompletion = true }
                        .disabled(!book.unmetPrerequisites(task, on: day).isEmpty || (profile.study.active != nil && timer == nil))
                }
            }
        }
    }

    private var configuration: some View {
        Group {
            Picker("Mode", selection: $mode) {
                ForEach(StudyMode.allCases) { Text($0.title).tag($0) }
            }
            if mode != .stopwatch {
                Stepper("Focus: \(minutes) min", value: $minutes, in: 1...1440)
            }
            if mode == .pomodoro { Text("Includes short and long breaks.").foregroundStyle(.secondary) }
            Button("Start focus", systemImage: "play.fill") {
                if model.startTaskFocus(taskID, mode: mode, minutes: minutes) { originalDay = QuestDay() }
            }
        }
    }

    @ViewBuilder
    private func activeControls(_ timer: StudyTimer) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = timer.elapsed(at: context.date)
            let remaining = timer.plan.limit(for: timer.phase).map { max(0, $0 - elapsed) }
            let expired = timer.deadline.map { $0 <= context.date } ?? false
            VStack(alignment: .leading, spacing: 4) {
                Text(timer.phase.title).font(.subheadline).foregroundStyle(.secondary)
                Text(studyClock(Int(remaining.map { $0.rounded(.up) } ?? elapsed)))
                    .font(.largeTitle.monospacedDigit())
            }
            .onChange(of: expired, initial: true) { _, expired in
                if expired { model.reconcileFocus() }
            }
        }
        if timer.waiting {
            Button("Start \(timer.phase.title.lowercased())", systemImage: "play.fill") { act(.advance) }
        } else if timer.isPaused {
            Button("Resume", systemImage: "play.fill") { act(.resume) }
        } else {
            Button("Pause for a break", systemImage: "pause.fill") { act(.pause) }
        }
        if timer.phase != .focus {
            Button("Skip break", systemImage: "forward.end") { act(.skipBreak) }
        }
        Button("Add quick note", systemImage: "pencil") {
            notes = timer.plan.notes
            editingNote = true
        }
        Button("Continue later") {
            if act(.pause) { dismiss() }
        }
        Button("Stop and save") { act(.stop) }
    }

    private var switcher: some View {
        NavigationStack {
            List {
                let book = model.profile.questBook
                let candidates = book.quests.filter { $0.id != taskID && book.matchesLifeProfile($0.lifeProfileID) }
                ForEach(candidates) { candidate in
                    Button(candidate.title) { replacement = candidate.id }
                }
                if candidates.isEmpty { Text("No other tasks in this profile.").foregroundStyle(.secondary) }
            }
            .navigationTitle("Switch task")
            .toolbar { Button("Cancel") { switching = false } }
            .confirmationDialog(timer == nil ? "Open this task?" : "Save this session and start another?",
                                isPresented: Binding(get: { replacement != nil }, set: { if !$0 { replacement = nil } }),
                                presenting: replacement) { choice in
                Button(timer == nil ? "Open task" : "Save and switch") {
                    if timer != nil && !model.startTaskFocus(choice, mode: mode, minutes: minutes, replacing: taskID) { return }
                    taskID = choice
                    originalDay = QuestDay()
                    switching = false
                }
            }
        }
    }

    @discardableResult
    private func act(_ action: StudyAction) -> Bool {
        model.changeStudy { book in
            guard book.active?.plan.taskFocus?.taskID == taskID else { throw StudyError.active }
            book.act(action, at: .now)
        }
    }
}
