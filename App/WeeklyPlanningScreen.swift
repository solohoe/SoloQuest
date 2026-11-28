import SwiftUI

/// A short weekly ritual: review last week, settle unfinished goals, set this week's goals and key tasks.
struct WeeklyPlanningScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var goalTitle = ""
    @State private var taskTitle = ""

    var body: some View {
        let profile = model.profile
        let book = profile.questBook
        let calendar = QuestDay.calendar
        let today = QuestDay()
        let weekStart = QuestBook.weekStart(of: today)
        let startDate = weekStart.date() ?? .now
        let lastStart = QuestDay(calendar.date(byAdding: .day, value: -7, to: startDate) ?? startDate)
        let weekEnd = QuestDay(calendar.date(byAdding: .day, value: 6, to: startDate) ?? startDate)
        let inLastWeek: (QuestDay) -> Bool = { $0 >= lastStart && $0 < weekStart }
        let inThisWeek: (QuestDay) -> Bool = { $0 >= weekStart && $0 <= weekEnd }
        List {
            Section("Last week") {
                let done = book.records.filter { record in
                    record.status == .complete && record.completedAt.map { inLastWeek(QuestDay($0)) } == true
                }.count
                let minutes = profile.study.sessions.filter { inLastWeek($0.day) }.reduce(0) { $0 + $1.seconds } / 60
                let goals = book.quests.filter { $0.period == .weekly && ($0.deadline.map(inLastWeek) ?? false) }
                let goalsDone = goals.filter { book.record(for: $0, on: today)?.status == .complete }.count
                HStack {
                    stat("\(done)", "Tasks done")
                    Divider()
                    stat("\(minutes / 60)h \(minutes % 60)m", "Studied")
                    Divider()
                    stat(goals.isEmpty ? "–" : "\(goalsDone)/\(goals.count)", "Weekly goals")
                }
                let habits = book.quests.filter { $0.period == .daily && $0.recurrence != .once && !$0.paused }
                if let best = habits.map({ ($0, book.currentStreak(for: $0, through: today)) }).max(by: { $0.1 < $1.1 }), best.1 >= 2 {
                    Label("Best streak: \(best.0.title), \(best.1) days", systemImage: "flame").font(.subheadline)
                }
            }
            let unfinished = book.unfinishedWeeklyGoals(today: today)
            if !unfinished.isEmpty {
                Section {
                    ForEach(unfinished) { goal in
                        HStack {
                            Text(goal.title)
                            Spacer()
                            Button("This week") {
                                _ = model.changeQuests { try $0.carryGoalToThisWeek(goal.id, today: today) }
                            }
                            .buttonStyle(.bordered)
                            Button("Drop", role: .destructive) {
                                _ = model.changeQuests { try $0.dropGoal(goal.id) }
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text("Unfinished goals")
                } footer: {
                    Text("Carried goals keep their progress. Dropped goals stay in your history as skipped.")
                }
            }
            Section("This week's goals") {
                ForEach(book.quests.filter { $0.period == .weekly && ($0.deadline.map(inThisWeek) ?? false) }) { goal in
                    TaskCheckRow(model: model, quest: goal, day: today)
                }
                entry("Add a weekly goal", text: $goalTitle) { addGoal(today: today) }
            }
            Section {
                let keyTasks = book.quests.filter { task in
                    task.period == .daily && task.recurrence == .once && inThisWeek(task.start) && task.start >= today
                }.sorted { $0.start < $1.start }
                ForEach(keyTasks) { task in
                    LabeledContent(task.title) {
                        Text(task.start.date()?.formatted(.dateTime.weekday(.abbreviated)) ?? "")
                    }
                }
                entry("Add a task, e.g. Call the bank on Tuesday", text: $taskTitle) { addTask(today: today) }
            } header: {
                Text("Key tasks")
            }
            Section {
                Button {
                    _ = model.changeQuests { $0.markWeekPlanned(today: today) }
                    dismiss()
                } label: {
                    Label("Done planning", systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        }
        .navigationTitle("Plan your week")
        .scrollDismissesKeyboard(.immediately)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func entry(_ prompt: String, text: Binding<String>, submit: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            TextField(prompt, text: text).submitLabel(.done).onSubmit(submit)
        }
    }

    private func addGoal(today: QuestDay) {
        let text = goalTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var goal = CaptureSuggestion.parse(text).task(period: .weekly, profile: model.profile.questBook.activeLifeProfile?.id,
                                                      projects: model.profile.questBook.allProjects)
        goal.start = today
        goal.deadline = QuestPeriod.weekly.defaultDeadline()
        TaskDefaults.apply(to: &goal, skills: model.profile.progression.skills)
        if model.changeQuests({ try $0.save(goal, today: today) }) { goalTitle = "" }
    }

    private func addTask(today: QuestDay) {
        let text = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var task = CaptureSuggestion.parse(text).task(period: .daily, profile: model.profile.questBook.activeLifeProfile?.id,
                                                      projects: model.profile.questBook.allProjects)
        TaskDefaults.apply(to: &task, skills: model.profile.progression.skills)
        if model.changeQuests({ try $0.save(task, today: today) }) { taskTitle = "" }
    }
}
