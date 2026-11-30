import SwiftUI

struct ProgressionSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let progression = model.profile.progression
        let scale = progression.settings.curveScale
        let level = model.profile.characterLevel
        Section("Progression") {
            LabeledContent("Character level", value: level.formatted())
            XPProgress(xp: model.profile.cycleXP, scale: scale)
            if model.profile.prestigeRank > 0 {
                LabeledContent("Prestige", value: PrestigeRules.name(model.profile.prestigeRank))
                LabeledContent("Lifetime level", value: model.profile.lifetimeLevel.formatted())
            }
            LabeledContent("Gold", value: model.profile.availableGold.formatted())
            LabeledContent("Current streak", value: progression.currentStreak.formatted())
            LabeledContent("Best streak", value: progression.bestStreak.formatted())
            if model.profile.survivalEnabled {
                LabeledContent("Health", value: "\(progression.health) / 100")
                if progression.health == 0 {
                    Label("Weakened", systemImage: "heart.slash").foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct XPProgress: View {
    let xp: Int
    let scale: Int

    var body: some View {
        let level = LevelCurve.level(for: xp, scale: scale)
        let start = LevelCurve.threshold(level, scale: scale)
        let next = LevelCurve.threshold(level + 1, scale: scale)
        VStack(alignment: .leading, spacing: 6) {
            Text("\(xp.formatted()) XP")
            if level < 99 {
                ProgressView(value: Double(xp - start), total: Double(next - start)) {
                    Text("\((next - xp).formatted()) XP to level \(level + 1)").font(.caption)
                }
            } else {
                Text("Maximum level").font(.caption)
            }
        }
    }
}

struct SkillBookScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft: Skill?
    @State private var showArchived = false

    var body: some View {
        let progression = model.profile.progression
        let book = model.profile.questBook
        let skills = progression.skills.filter { (showArchived || !$0.archived) && book.matchesLifeProfile($0.lifeProfileID) }
        let scale = progression.settings.curveScale
        let totalXP = progression.skills.map { progression.xp(for: $0.id) }
        List {
            Section("Skill book") {
                LabeledContent("Total skill level", value: totalXP.map { LevelCurve.level(for: $0, scale: scale) }.reduce(0, +).formatted())
                LabeledContent("Total skill XP", value: totalXP.reduce(0, +).formatted())
                Toggle("Show archived skills", isOn: $showArchived)
            }
            Section("Skills") {
                ForEach(skills) { skill in
                    NavigationLink {
                        skillDetails(id: skill.id)
                    } label: {
                        SkillProgressRow(skill: skill, xp: progression.xp(for: skill.id), scale: scale,
                                         tint: color(for: skill.color))
                    }
                }
                .onMove { offsets, destination in
                    var order = skills.map(\.id)
                    order.move(fromOffsets: offsets, toOffset: destination)
                    model.changeProgression { progression in
                        let byID = Dictionary(uniqueKeysWithValues: progression.skills.map { ($0.id, $0) })
                        let selected = Set(order)
                        var ordered = order.compactMap { byID[$0] }.makeIterator()
                        for index in progression.skills.indices where selected.contains(progression.skills[index].id) {
                            if let skill = ordered.next() { progression.skills[index] = skill }
                        }
                    }
                }
                Menu("Add from templates", systemImage: "list.bullet") {
                    ForEach(Skill.templates, id: \.self) { template in
                        Button(template) {
                            var skill = Skill()
                            skill.name = template
                            skill.lifeProfileID = book.activeLifeProfile?.id
                            draft = skill
                        }
                    }
                }
            }
        }
        .navigationTitle("Skills")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New skill", systemImage: "plus") { draft = Skill(lifeProfileID: book.activeLifeProfile?.id) }
            }
        }
        .sheet(item: $draft) { skill in
            SkillEditor(skill: skill, profiles: book.lifeWorkspace.profiles) { edited in
                model.changeProgression { try $0.saveSkill(edited) }
            }
        }
    }

    private func skillDetails(id: UUID) -> some View {
        let profile = model.profile
        let progression = profile.progression
        let skill = progression.skills.first { $0.id == id }
        let history = progression.ledger.filter { ($0.skillXP[id] ?? 0) > 0 }
        let related = profile.questBook.quests.filter { ($0.skillWeights?[id] ?? 0) > 0 }
        return List {
            XPProgress(xp: progression.xp(for: id), scale: progression.settings.curveScale)
            if skill?.archived == true { Text("Archived").foregroundStyle(.secondary) }
            NavigationLink("Learning roadmap") { SkillRoadmapScreen(model: model, skillID: id) }
            Section("Related tasks") {
                if related.isEmpty { Text("Pick this skill when you add or edit a task.").foregroundStyle(.secondary) }
                ForEach(related) { task in
                    NavigationLink { QuestDetail(model: model, id: task.id) } label: {
                        LabeledContent(task.title, value: "\(task.skillWeights?[id] ?? 0)%")
                    }
                }
            }
            Section("XP history") {
                if history.isEmpty { Text("No XP earned yet.").foregroundStyle(.secondary) }
                ForEach(Array(history.reversed())) { entry in
                    VStack(alignment: .leading) {
                        LabeledContent(entry.title, value: "\(entry.skillXP[id] ?? 0) XP")
                        if let day = entry.day.date() { Text(day, format: .dateTime.month().day().year()).font(.caption) }
                        if !entry.active { Text("Reversed").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        .navigationTitle(skill?.name ?? "Skill")
        .toolbar { Button("Edit skill") { draft = skill } }
    }

    private func color(for name: String) -> Color {
        switch name {
        case "green": Color(red: 0.26, green: 0.57, blue: 0.32)
        case "blue": .blue
        case "orange": .orange
        case "purple": .purple
        default: .primary
        }
    }
}

private struct SkillEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var skill: Skill
    let profiles: [LifeProfile]
    let save: (Skill) -> Void

    init(skill: Skill, profiles: [LifeProfile], save: @escaping (Skill) -> Void) {
        _skill = State(initialValue: skill)
        self.profiles = profiles
        self.save = save
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Skill name", text: $skill.name)
                Picker("Icon", selection: $skill.icon) {
                    ForEach(["sparkles", "book", "figure.run", "bolt", "star", "target"], id: \.self) {
                        Label($0.capitalized, systemImage: $0).tag($0)
                    }
                }
                Picker("Color", selection: $skill.color) {
                    ForEach(["green", "blue", "orange", "purple"], id: \.self) { Text($0.capitalized).tag($0) }
                }
                if !profiles.isEmpty {
                    Picker("Life profile", selection: $skill.lifeProfileID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(profiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Toggle("Archived", isOn: $skill.archived)
            }
            .navigationTitle("Skill")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(skill)
                        dismiss()
                    }
                    .disabled(skill.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct ProgressionSettingsScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var settings = RewardSettings()
    @State private var restingDays = 1

    var body: some View {
        Form {
            Section("Task rewards") {
                reward("Daily", reward: $settings.daily)
                reward("Weekly", reward: Binding(get: { settings.weekly ?? RewardSettings.defaultWeekly },
                                                 set: { settings.weekly = $0 }))
                reward("Monthly", reward: $settings.monthly)
                reward("Yearly", reward: $settings.yearly)
            }
            Section("Bonuses") {
                reward("Perfect day", reward: $settings.perfect)
                reward("Seven-day streak", reward: $settings.seven)
                reward("Thirty-day streak", reward: $settings.thirty)
            }
            Section("Level curve") {
                Stepper("Curve scale: \(settings.curveScale)", value: $settings.curveScale, in: 1...100)
                Text("Changing the curve recalculates levels from your saved XP.").font(.footnote)
            }
            Section("Daily health adjustments") {
                ForEach(Array(["100%", "75–99%", "50–74%", "25–49%", "Below 25%"].enumerated()), id: \.offset) { tier in
                    Stepper("\(tier.element): \(settings.healthAdjustments[tier.offset]) HP",
                            value: $settings.healthAdjustments[tier.offset], in: -100...100)
                }
                Stepper("\(restingDays) rest days", value: $restingDays, in: 1...90)
                Button("Start rest period") {
                    let calendar = QuestDay.calendar
                    if let last = calendar.date(byAdding: .day, value: restingDays - 1, to: .now) {
                        model.changeProgression { $0.restThrough = QuestDay(last, calendar: calendar) }
                    }
                }
                if let end = model.profile.progression.restThrough?.date(), QuestDay(end) >= QuestDay() {
                    LabeledContent("Rest through") { Text(end, format: .dateTime.month().day().year()) }
                    Button("End rest period") { model.changeProgression { $0.restThrough = nil } }
                }
            }
            NavigationLink("Reward history") {
                List(Array(model.profile.progression.ledger.reversed())) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                        Text("\(entry.reward.xp) XP · \(entry.reward.gold) gold")
                        if !entry.active { Text("Reversed").foregroundStyle(.secondary) }
                        if let day = entry.day.date() { Text(day, format: .dateTime.month().day().year()).font(.caption) }
                    }
                }
                .navigationTitle("Reward history")
            }
        }
        .navigationTitle("Progression settings")
        .toolbar {
            Button("Save") { model.changeProgression { $0.settings = settings } }
                .disabled(settings == model.profile.progression.settings)
        }
        .onAppear { settings = model.profile.progression.settings }
    }

    private func reward(_ label: String, reward: Binding<Reward>) -> some View {
        DisclosureGroup(label) {
            Stepper("XP: \(reward.wrappedValue.xp)", value: reward.xp, in: 0...100_000)
            Stepper("Gold: \(reward.wrappedValue.gold)", value: reward.gold, in: 0...100_000)
        }
    }
}

/// A skill's level with a bar showing progress toward the next level.
struct SkillProgressRow: View {
    let skill: Skill
    let xp: Int
    let scale: Int
    let tint: Color

    var body: some View {
        let level = LevelCurve.level(for: xp, scale: scale)
        let start = LevelCurve.threshold(level, scale: scale)
        let next = LevelCurve.threshold(level + 1, scale: scale)
        let maxed = level >= 99
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(skill.name, systemImage: skill.icon).foregroundStyle(tint)
                Spacer()
                Text("Level \(level)").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            ProgressView(value: maxed ? 1 : Double(xp - start), total: maxed ? 1 : Double(max(1, next - start)))
                .tint(tint == .primary ? .accentColor : tint)
            Text(maxed ? "\(xp.formatted()) XP · Max level" : "\(xp.formatted()) XP · \((next - xp).formatted()) to level \(level + 1)")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
