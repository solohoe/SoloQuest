import SwiftUI

struct RealRewardScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft: RealReward?
    @State private var showArchived = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let profile = model.profile
            let rewards = profile.realRewards.rewards.filter { reward in
                (showArchived || !reward.archived) && profile.realRewardInScope(reward)
            }
            let states = Dictionary(uniqueKeysWithValues: rewards.map { ($0.id, profile.realRewardState($0, now: context.date)) })
            List {
                Section {
                    LabeledContent("Available gold", value: profile.availableGold.formatted())
                    if profile.goldOwed > 0 {
                        Text("\(profile.goldOwed) gold will be covered by future rewards.").foregroundStyle(.secondary)
                    }
                    Text("Set treats you’ll enjoy in real life, then earn them with gold and progress.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if rewards.isEmpty {
                    Section {
                        Text("Create a reward or start from a suggestion.").foregroundStyle(.secondary)
                    }
                }
                group("Ready to claim", rewards.filter { states[$0.id] == .ready }, profile: profile, now: context.date)
                group("In progress", rewards.filter { states[$0.id]?.inProgress == true }, profile: profile, now: context.date)
                group("Claimed", rewards.filter { states[$0.id] == .claimed }, profile: profile, now: context.date)
                if showArchived {
                    group("Archived", rewards.filter(\.archived), profile: profile, now: context.date)
                }
                Section {
                    NavigationLink("Claim history") { RealRewardHistory(model: model) }
                    Toggle("Show archived rewards", isOn: $showArchived)
                }
            }
        }
        .navigationTitle("Real-life rewards")
        .toolbar {
            Menu("New reward", systemImage: "plus") {
                Button("Custom reward", systemImage: "square.and.pencil") { draft = fresh(RealReward()) }
                Section("Suggestions") {
                    ForEach(RealReward.suggestions, id: \.title) { suggestion in
                        Button(suggestion.title, systemImage: suggestion.icon) { draft = fresh(suggestion) }
                    }
                }
            }
        }
        .sheet(item: $draft) { RealRewardEditor(model: model, reward: $0) }
    }

    private func fresh(_ template: RealReward) -> RealReward {
        var reward = template
        reward.id = UUID()
        reward.created = .now
        reward.lifeProfileID = model.profile.questBook.activeLifeProfile?.id
        return reward
    }

    @ViewBuilder
    private func group(_ title: String, _ rewards: [RealReward], profile: Profile, now: Date) -> some View {
        if !rewards.isEmpty {
            Section(title) {
                ForEach(rewards) { reward in
                    NavigationLink {
                        RealRewardDetail(model: model, id: reward.id)
                    } label: {
                        RealRewardRow(reward: reward, state: profile.realRewardState(reward, now: now),
                                      affordable: profile.availableGold >= reward.cost)
                    }
                }
            }
        }
    }
}

private struct RealRewardRow: View {
    let reward: RealReward
    let state: RealRewardState
    let affordable: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: reward.icon).font(.title3).foregroundStyle(.tint).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(reward.title).font(.headline)
                Text(realRewardStatus(state, affordable: affordable, cost: reward.cost))
                    .font(.subheadline).foregroundStyle(.secondary)
                if case .locked(let progress, let target) = state {
                    ProgressView(value: Double(min(progress, target)), total: Double(max(1, target)))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private func realRewardStatus(_ state: RealRewardState, affordable: Bool, cost: Int) -> String {
    let price = cost == 0 ? "Free" : "\(cost) gold"
    switch state {
    case .ready: return affordable ? "Ready · \(price)" : "Earned · needs \(price)"
    case .locked(let progress, let target): return "\(min(progress, target)) of \(target) · \(price)"
    case .cooling(let until):
        let date = until.date()?.formatted(.dateTime.weekday().month().day()) ?? until.widgetKey
        return "Available again \(date)"
    case .claimed: return "Claimed"
    case .archived: return "Archived"
    }
}

private func requirementSummary(_ reward: RealReward, goal: String?) -> String {
    switch reward.requirement {
    case .none: "No requirement beyond its price."
    case .level: "Reach character level \(reward.target)."
    case .streak: "Hold a streak of \(reward.target) perfect days."
    case .completedTasks: "Complete \(reward.target) tasks" + (reward.repeatable ? " for each claim." : ".")
    case .focusMinutes: "Record \(reward.target) timed focus minutes" + (reward.repeatable ? " for each claim." : ".")
    case .dungeonVictories: "Win \(reward.target) dungeons" + (reward.repeatable ? " for each claim." : ".")
    case .goal: "Complete " + (goal ?? "the selected quest") + (reward.repeatable ? " for each claim." : ".")
    }
}

private struct RealRewardDetail: View {
    @ObservedObject var model: ProfileModel
    let id: UUID
    @State private var editing: RealReward?
    @State private var claiming = false
    @State private var refunding: RealRewardRedemption?
    @State private var claimID = UUID()

    var body: some View {
        if let reward = model.profile.realRewards.rewards.first(where: { $0.id == id }) {
            TimelineView(.everyMinute) { context in
                let profile = model.profile
                let state = profile.realRewardState(reward, now: context.date)
                let affordable = profile.availableGold >= reward.cost
                let goal = profile.questBook.quests.first { $0.id == reward.goalID }?.title
                let claims = profile.realRewards.redemptions.filter { $0.rewardID == reward.id }.sorted { $0.date > $1.date }
                List {
                    Section {
                        Label(reward.title, systemImage: reward.icon).font(.title3.bold())
                        if !reward.detail.isEmpty { Text(reward.detail) }
                        LabeledContent("Price", value: reward.cost == 0 ? "Free" : "\(reward.cost) gold")
                        LabeledContent("Status", value: realRewardStatus(state, affordable: affordable, cost: reward.cost))
                    }
                    Section("How to earn it") {
                        Text(requirementSummary(reward, goal: goal))
                        if case .locked(let progress, let target) = state {
                            ProgressView(value: Double(min(progress, target)), total: Double(max(1, target))) {
                                Text("\(min(progress, target)) of \(target)")
                            }
                        }
                        LabeledContent("Repeats", value: reward.repeatable ? reward.cooldown.title : "One time")
                        if reward.requirement.restartsAfterClaim && reward.repeatable {
                            Text("Progress restarts after each claim.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if state == .ready {
                        Section {
                            Button("Claim reward", systemImage: "gift") {
                                claimID = UUID()
                                claiming = true
                            }
                            .disabled(!affordable)
                            if !affordable {
                                Text("Earn \(reward.cost - profile.availableGold) more gold to claim this.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !claims.isEmpty {
                        Section("Claims") {
                            ForEach(claims) { claim in
                                claimRow(claim)
                            }
                        }
                    }
                    Section {
                        Button("Edit reward") { editing = reward }
                        Button(reward.archived ? "Restore reward" : "Archive reward") {
                            model.changeGame { $0.setRealReward(reward.id, archived: !reward.archived) }
                        }
                        if claims.isEmpty {
                            Button("Delete reward", role: .destructive) {
                                model.changeGame { $0.removeRealReward(reward.id) }
                            }
                        }
                    }
                }
            }
            .navigationTitle(reward.title)
            .sheet(item: $editing) { RealRewardEditor(model: model, reward: $0) }
            .confirmationDialog("Claim \(reward.title)?", isPresented: $claiming, titleVisibility: .visible) {
                Button(reward.cost == 0 ? "Claim" : "Claim for \(reward.cost) gold") {
                    let claim = claimID
                    model.changeGame { try $0.redeemRealReward(reward.id, claim: claim) }
                }
            } message: {
                Text("Enjoy it in real life. You can undo a claim from its history.")
            }
            .confirmationDialog("Undo this claim?", isPresented: Binding(
                get: { refunding != nil }, set: { if !$0 { refunding = nil } }
            ), titleVisibility: .visible, presenting: refunding) { claim in
                Button("Undo and return \(claim.cost) gold") {
                    model.changeGame { $0.refundRealReward(claim.id) }
                }
            } message: { _ in
                Text("The receipt stays in your history, marked as undone.")
            }
        } else {
            ContentUnavailableView("Reward unavailable", systemImage: "gift")
        }
    }

    private func claimRow(_ claim: RealRewardRedemption) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(claim.date, format: .dateTime.month().day().hour().minute())
                Text(claim.active ? "\(claim.cost) gold" : "Undone").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if claim.active {
                Button("Undo") { refunding = claim }.buttonStyle(.borderless)
            }
        }
    }
}

struct RealRewardHistory: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let claims = model.profile.realRewards.redemptions.sorted { $0.date > $1.date }
        let active = claims.filter(\.active)
        List {
            Section {
                LabeledContent("Rewards claimed", value: active.count.formatted())
                LabeledContent("Gold spent", value: active.reduce(0) { $0 + $1.cost }.formatted())
            }
            if claims.isEmpty {
                Text("Claimed rewards appear here.").foregroundStyle(.secondary)
            } else {
                Section("History") {
                    ForEach(claims) { claim in
                        LabeledContent {
                            Text(claim.active ? "\(claim.cost) gold" : "Undone")
                        } label: {
                            Text(claim.title)
                            Text(claim.date, format: .dateTime.year().month().day())
                        }
                    }
                }
            }
        }
        .navigationTitle("Claim history")
    }
}

private struct RealRewardEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var reward: RealReward

    init(model: ProfileModel, reward: RealReward) {
        self.model = model
        _reward = State(initialValue: reward)
    }

    var body: some View {
        let book = model.profile.questBook
        NavigationStack {
            Form {
                Section("Reward") {
                    TextField("Name", text: $reward.title)
                    TextField("Notes", text: $reward.detail, axis: .vertical)
                    Picker("Icon", selection: $reward.icon) {
                        ForEach(RealReward.icons, id: \.self) { Label($0, systemImage: $0).labelStyle(.iconOnly).tag($0) }
                    }
                    Stepper(reward.cost == 0 ? "Free" : "\(reward.cost) gold", value: $reward.cost, in: 0...100_000, step: 10)
                }
                Section("Requirement") {
                    Picker("Earn by", selection: $reward.requirement) {
                        ForEach(RealRewardRequirement.allCases) { Text($0.title).tag($0) }
                    }
                    switch reward.requirement {
                    case .none:
                        EmptyView()
                    case .goal:
                        Picker("Quest", selection: $reward.goalID) {
                            Text("Select a quest").tag(UUID?.none)
                            ForEach(book.quests.filter { !$0.paused || $0.id == reward.goalID }) { quest in
                                Text(quest.title).tag(Optional(quest.id))
                            }
                        }
                    default:
                        Stepper("Target: \(reward.target)", value: $reward.target, in: 1...1_000_000,
                                step: reward.requirement == .focusMinutes ? 15 : 1)
                    }
                    if reward.requirement.restartsAfterClaim {
                        Text("Only progress after the reward is created, or after its latest claim, counts.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Availability") {
                    Toggle("Repeatable", isOn: $reward.repeatable)
                    if reward.repeatable {
                        Picker("Cooldown", selection: $reward.cooldown) {
                            ForEach(RealRewardCooldown.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    if !book.lifeWorkspace.profiles.isEmpty {
                        Picker("Life profile", selection: $reward.lifeProfileID) {
                            Text("All profiles").tag(UUID?.none)
                            ForEach(book.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                }
            }
            .navigationTitle("Reward")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let input = reward
                        if model.changeGame({ try $0.saveRealReward(input) }) { dismiss() }
                    }
                }
            }
        }
    }
}

struct RealRewardSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let ready = model.profile.readyRealRewards
        if !ready.isEmpty {
            Section("Real-life rewards") {
                NavigationLink {
                    RealRewardScreen(model: model)
                } label: {
                    LabeledContent(ready.count == 1 ? ready[0].title : "Rewards ready",
                                   value: ready.count == 1 ? "Ready" : ready.count.formatted())
                }
            }
        }
    }
}
