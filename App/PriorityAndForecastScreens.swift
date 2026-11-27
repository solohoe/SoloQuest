import SwiftUI

struct PrioritiesScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var matrix = false
    @State private var adjusting = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let book = model.profile.questBook
            let items = book.recommendations(at: context.date)
            List {
                Section {
                    LifeProfileMenu(model: model)
                    Picker("View", selection: $matrix) {
                        Text("Recommendations").tag(false)
                        Text("Eisenhower matrix").tag(true)
                    }
                    .pickerStyle(.menu)
                }
                if matrix {
                    ForEach(TaskQuadrant.allCases) { quadrant in
                        Section(quadrant.title) {
                            let matching = items.filter { $0.quadrant == quadrant }
                            if matching.isEmpty { Text("No tasks").foregroundStyle(.secondary) }
                            ForEach(matching) { row($0) }
                        }
                    }
                } else {
                    Section("Ready to work on") {
                        let ready = items.filter { !$0.blocked }
                        if ready.isEmpty { Text("No open tasks ready in this view.").foregroundStyle(.secondary) }
                        ForEach(ready) { row($0) }
                    }
                    let blocked = items.filter(\.blocked)
                    if !blocked.isEmpty { Section("Blocked") { ForEach(blocked) { row($0) } } }
                }
            }
        }
        .navigationTitle("What to work on")
        .toolbar { Button("Adjust") { adjusting = true } }
        .sheet(isPresented: $adjusting) {
            PriorityPreferencesSheet(model: model, initial: model.profile.questBook.priorityPreferences ?? PriorityPreferences())
        }
    }

    private func row(_ item: TaskRecommendation) -> some View {
        NavigationLink {
            QuestDetail(model: model, id: item.task.id)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.task.title).font(.headline)
                if let minutes = item.task.estimatedMinutes, minutes > 0 {
                    Text("\(minutes) min estimated").font(.caption)
                }
                Text(item.reasons.isEmpty ? "Open and ready" : item.reasons.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct PriorityPreferencesSheet: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var preferences: PriorityPreferences

    init(model: ProfileModel, initial: PriorityPreferences) {
        self.model = model
        _preferences = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Stepper("Available time: \(preferences.availableMinutes) min",
                        value: $preferences.availableMinutes, in: 0...480, step: 5)
                Picker("Energy", selection: $preferences.energy) {
                    ForEach(PlanningEnergy.allCases) { Text($0.rawValue.capitalized).tag($0) }
                }
                Toggle("Favor approaching deadlines", isOn: $preferences.favorDeadlines)
            }
            .navigationTitle("Recommendation settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.changeQuests({ $0.priorityPreferences = preferences }) { dismiss() }
                    }
                }
            }
        }
    }
}

struct GoalForecastScreen: View {
    @ObservedObject var model: ProfileModel
    let id: UUID

    var body: some View {
        let book = model.profile.questBook
        let goal = book.quests.first { $0.id == id }
        List {
            if let goal, let forecast = book.forecast(for: goal, on: QuestDay()) {
                Section {
                    Text(goal.title).font(.headline)
                    LabeledContent("Status", value: forecast.status.rawValue)
                    if let deadline = goal.deadline?.date() {
                        LabeledContent("Deadline") { Text(deadline, format: .dateTime.year().month().day()) }
                    }
                    LabeledContent(forecast.daysLeft < 0 ? "Days overdue" : "Days remaining",
                                   value: abs(forecast.daysLeft).formatted())
                    LabeledContent("Current progress", value: quantity(forecast.current, goal: goal))
                    LabeledContent("Remaining", value: quantity(forecast.remaining, goal: goal))
                }
                Section("Pace estimate") {
                    LabeledContent("Required per day", value: quantity(forecast.requiredDaily, goal: goal))
                    LabeledContent("Required per week", value: quantity(forecast.requiredDaily * 7, goal: goal))
                    LabeledContent("Recent daily pace", value: forecast.recentDaily.map { quantity($0, goal: goal) } ?? "No recent progress data")
                    if let estimate = forecast.estimatedDate?.date() {
                        LabeledContent("Estimated completion") { Text(estimate, format: .dateTime.year().month().day()) }
                    }
                    Text("Estimates use the last seven days of recorded changes. Earlier manual progress stays in your total.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Text("A numeric goal with a deadline can show a forecast.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Goal forecast")
    }

    private func quantity(_ amount: Decimal, goal: Quest) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        let number = formatter.string(from: NSDecimalNumber(decimal: amount)) ?? amount.formatted()
        let unit = goal.unit.isEmpty ? (goal.measure == .duration ? "min" : "units") : goal.unit
        return number + " " + unit
    }
}
