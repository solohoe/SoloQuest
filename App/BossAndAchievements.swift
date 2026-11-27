import SwiftUI

struct BossScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft: Boss?

    var body: some View {
        let profile = model.profile
        List {
            if profile.game.bosses.isEmpty {
                Text("Create a boss from a monthly or yearly quest.").foregroundStyle(.secondary)
            }
            ForEach(profile.game.bosses) { boss in
                NavigationLink {
                    BossDetail(model: model, id: boss.id)
                } label: {
                    let progress = profile.game.progress(boss, quests: profile.questBook, study: profile.study)
                    LabeledContent(boss.name, value: progress.won ? "Victory" : "\(boss.maximum - progress.damage) HP")
                }
            }
        }
        .navigationTitle("Boss battles")
        .toolbar {
            Button("New boss", systemImage: "plus") {
                var boss = Boss()
                let calendar = QuestDay.calendar
                if let next = calendar.date(byAdding: .month, value: 1, to: boss.started) {
                    boss.deadline = QuestDay(next)
                }
                draft = boss
            }
        }
        .sheet(item: $draft) { BossEditor(model: model, boss: $0) }
    }
}

private struct BossDetail: View {
    @ObservedObject var model: ProfileModel
    let id: UUID
    @State private var draft: Boss?

    var body: some View {
        if let boss = model.profile.game.bosses.first(where: { $0.id == id }) {
            let profile = model.profile
            let progress = profile.game.progress(boss, quests: profile.questBook, study: profile.study)
            List {
                BossPortrait(look: boss.look, won: progress.won)
                Section("Battle") {
                    ProgressView(value: Double(boss.maximum - progress.damage), total: Double(boss.maximum)) {
                        Text("\(boss.maximum - progress.damage) / \(boss.maximum) boss HP")
                    }
                    if progress.won {
                        Label("Victory", systemImage: "sparkles").foregroundStyle(.tint)
                    } else if progress.damage >= boss.maximum {
                        Text("Preparation complete. Finish the real-world goal to win.")
                    }
                    if let goal = profile.questBook.quests.first(where: { $0.id == boss.goal }) {
                        LabeledContent(goal.title, value: progress.goalCompleted ? "Complete" : "Open")
                    }
                    if let deadline = boss.deadline?.date() {
                        LabeledContent("Deadline") { Text(deadline, format: .dateTime.year().month().day()) }
                        if !progress.won, let day = boss.deadline, day < QuestDay() {
                            Text("Overdue").foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Victory reward", value: "\(boss.prize.xp) XP · \(boss.prize.gold) gold")
                }
                Section("Preparation") {
                    ForEach(profile.questBook.quests.filter { boss.linkedQuests.contains($0.id) }) { Text($0.title) }
                    LabeledContent("Damage per linked quest", value: boss.questDamage.formatted())
                    LabeledContent("Damage per linked study minute", value: boss.studyDamage.formatted())
                    Text("Choose this boss in Study session setup to deal study damage.").font(.footnote)
                }
            }
            .navigationTitle(boss.name)
            .toolbar { Button("Edit boss") { draft = boss } }
            .sheet(item: $draft) { BossEditor(model: model, boss: $0) }
        }
    }
}

private struct BossEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var boss: Boss

    init(model: ProfileModel, boss: Boss) {
        self.model = model
        _boss = State(initialValue: boss)
    }

    var body: some View {
        let quests = model.profile.questBook.quests
        NavigationStack {
            Form {
                Section {
                    BossPortrait(look: boss.look, won: false)
                    TextField("Boss name", text: $boss.name)
                    Picker("Appearance", selection: $boss.look) {
                        ForEach(BossLook.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }
                }
                Section("Victory requirements") {
                    Picker("Real-world goal", selection: $boss.goal) {
                        Text("None").tag(UUID?.none)
                        ForEach(quests.filter { $0.period != .daily }) { Text($0.title).tag(Optional($0.id)) }
                    }
                    DatePicker("Deadline", selection: Binding(
                        get: { boss.deadline?.date() ?? boss.started },
                        set: { boss.deadline = QuestDay($0) }
                    ), in: QuestDay.calendar.startOfDay(for: boss.started)..., displayedComponents: .date)
                    Stepper("Maximum health: \(boss.maximum)", value: $boss.maximum, in: 10...10_000, step: 10)
                }
                Section("Preparation") {
                    Stepper("Damage per quest: \(boss.questDamage)", value: $boss.questDamage, in: 0...100)
                    Stepper("Damage per focused minute: \(boss.studyDamage)", value: $boss.studyDamage, in: 0...100)
                    ForEach(quests.filter { $0.id != boss.goal && $0.period != .yearly }) { quest in
                        Toggle(quest.title, isOn: Binding(
                            get: { boss.linkedQuests.contains(quest.id) },
                            set: { enabled in
                                if enabled { boss.linkedQuests.insert(quest.id) }
                                else { boss.linkedQuests.remove(quest.id) }
                            }
                        ))
                    }
                }
                Section("Victory reward") {
                    TextField("XP", value: $boss.prize.xp, format: .number).keyboardType(.numberPad)
                    TextField("Gold", value: $boss.prize.gold, format: .number).keyboardType(.numberPad)
                }
            }
            .navigationTitle("Boss battle")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var edited = boss
                        edited.prize.xp = min(100_000, max(0, edited.prize.xp))
                        edited.prize.gold = min(100_000, max(0, edited.prize.gold))
                        if model.changeGame({ profile in try profile.game.saveBoss(edited, quests: profile.questBook) }) {
                            dismiss()
                        }
                    }
                    .disabled(boss.goal == nil || boss.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct AchievementScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft: AchievementRule?

    var body: some View {
        let profile = model.profile
        let stats = profile.achievementStats
        List {
            ForEach(profile.game.achievements) { rule in
                let unlocked = profile.game.unlocked[rule.id]
                if rule.hidden && unlocked == nil {
                    Label("Hidden achievement", systemImage: "questionmark.circle").foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(rule.name, systemImage: rule.icon).font(.headline)
                        Text(rule.metric.title).font(.caption).foregroundStyle(.secondary)
                        if let unlocked {
                            Text("Unlocked \(unlocked.date.formatted(date: .abbreviated, time: .omitted))")
                                .font(.subheadline)
                        } else {
                            let progress = min(rule.target, stats.value(rule.metric))
                            ProgressView(value: Double(progress), total: Double(rule.target)) {
                                Text("\(progress.formatted()) / \(rule.target.formatted())")
                            }
                        }
                        let reward = unlocked?.reward ?? rule.reward
                        if reward.xp > 0 || reward.gold > 0 {
                            Text("\(reward.xp) XP · \(reward.gold) gold").font(.caption)
                        }
                    }
                }
            }
        }
        .navigationTitle("Achievements")
        .toolbar {
            Button("New achievement", systemImage: "plus") {
                draft = AchievementRule(id: UUID().uuidString, name: "", icon: "star", metric: .quests, target: 1)
            }
        }
        .sheet(item: $draft) { AchievementEditor(model: model, rule: $0) }
    }
}

private struct AchievementEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var rule: AchievementRule

    init(model: ProfileModel, rule: AchievementRule) {
        self.model = model
        _rule = State(initialValue: rule)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $rule.name)
                Picker("Track", selection: $rule.metric) {
                    ForEach(AchievementMetric.allCases) { Text($0.title).tag($0) }
                }
                Picker("Icon", selection: $rule.icon) {
                    ForEach(["star", "heart", "flame", "flag", "sparkles"], id: \.self) {
                        Label($0.capitalized, systemImage: $0).tag($0)
                    }
                }
                TextField("Target", value: $rule.target, format: .number).keyboardType(.numberPad)
                Toggle("Hide until unlocked", isOn: $rule.hidden)
                TextField("Reward XP", value: $rule.reward.xp, format: .number).keyboardType(.numberPad)
                TextField("Reward gold", value: $rule.reward.gold, format: .number).keyboardType(.numberPad)
            }
            .navigationTitle("New achievement")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var edited = rule
                        edited.name = edited.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        edited.reward.xp = min(100_000, max(0, edited.reward.xp))
                        edited.reward.gold = min(100_000, max(0, edited.reward.gold))
                        if model.changeGame({ profile in
                            guard !edited.name.isEmpty, (1...1_000_000).contains(edited.target) else {
                                throw GameError.invalidAchievement
                            }
                            profile.game.customAchievements.append(edited)
                        }) { dismiss() }
                    }
                }
            }
        }
    }
}

struct ActiveBossSummary: View {
    let profile: Profile

    var body: some View {
        let active = profile.game.bosses.first { boss in
            !profile.game.progress(boss, quests: profile.questBook, study: profile.study).won
        }
        if let boss = active {
            let progress = profile.game.progress(boss, quests: profile.questBook, study: profile.study)
            Section("Active boss") {
                LabeledContent(boss.name, value: "\(boss.maximum - progress.damage) / \(boss.maximum) HP")
            }
        }
    }
}
