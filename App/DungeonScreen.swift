import SwiftUI

struct DungeonScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var cadence: DungeonCadence = .daily
    @State private var editingRules = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let profile = model.profile
            let current = profile.currentDungeon(cadence, now: context.date)
            List {
                Section {
                    Picker("Dungeon", selection: $cadence) {
                        ForEach(DungeonCadence.allCases) { Text($0.title).tag($0) }
                    }
                    Text("Complete scheduled tasks or record focus time to deal damage.")
                        .foregroundStyle(.secondary)
                }
                if let current {
                    progress(current, profile: profile)
                } else {
                    Section {
                        Button("Enter \(cadence.title.lowercased())", systemImage: "shield") {
                            _ = model.changeGame { $0.enterDungeon(cadence, now: context.date) }
                        }
                        Text("Entering sets the eligible task roster and combat rules for this run.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                history(profile, excluding: current?.id)
            }
        }
        .navigationTitle("Dungeons")
        .toolbar { Button("Rules") { editingRules = true } }
        .sheet(isPresented: $editingRules) { DungeonRulesScreen(model: model) }
    }

    private func progress(_ run: DungeonRun, profile: Profile) -> some View {
        let progress = profile.dungeonProgress(run)
        let names = ["Moss Wisp", "Amber Sentinel", "Stone Watcher", "Vault Keeper", "Lantern Guardian"]
        return Group {
            Section {
                BossPortrait(look: progress.cleared == 0 ? .wisp : progress.cleared == 1 ? .golem : .guardian,
                             won: progress.won)
                ProgressView(value: Double(progress.damage), total: Double(progress.maxHealth)) {
                    Text(progress.won ? "Victory" : "\(progress.damage) of \(progress.maxHealth) damage")
                }
                LabeledContent("Victory reward", value: "\(run.reward.xp) XP · \(run.reward.gold) gold")
                if let end = run.end.date() {
                    LabeledContent("Ends") { Text(end, format: .dateTime.weekday().month().day()) }
                }
            }
            Section("Floors") {
                ForEach(run.floorHealth.indices, id: \.self) { index in
                    let name = index == run.floorHealth.count - 1 ? "Lantern Guardian" : names[index]
                    LabeledContent(name, value: index < progress.cleared ? "Defeated" : index == progress.cleared ? "Active" : "Ahead")
                }
            }
        }
    }

    @ViewBuilder
    private func history(_ profile: Profile, excluding current: String?) -> some View {
        let previous = (profile.game.dungeonRuns ?? []).filter { $0.id != current && $0.cadence == cadence }
            .sorted { $0.enteredOn > $1.enteredOn }
        if !previous.isEmpty {
            Section("Past runs") {
                ForEach(previous) { run in
                    let result = profile.dungeonProgress(run)
                    LabeledContent(run.enteredOn.widgetKey, value: result.won ? "Victory" : "\(result.cleared) floors")
                }
            }
        }
    }
}

private struct DungeonRulesScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var rules = DungeonSettings()

    var body: some View {
        NavigationStack {
            Form {
                Stepper("\(rules.questDamage) damage per quest", value: $rules.questDamage, in: 0...500, step: 10)
                Stepper("\(rules.focusDamagePerMinute) damage per focus minute", value: $rules.focusDamagePerMinute, in: 0...20)
                Stepper("\(rules.dailyFocusCap) eligible focus minutes per day", value: $rules.dailyFocusCap, in: 0...120, step: 5)
                Stepper("\(rules.perfectDayDamage) bonus damage for a perfect day", value: $rules.perfectDayDamage,
                        in: 0...500, step: 10)
                Text("These rules apply when you enter a new dungeon. Manual time logs don’t deal damage.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Dungeon rules")
            .onAppear { rules = model.profile.game.dungeonSettings ?? DungeonSettings() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.changeGame({ $0.game.dungeonSettings = rules }) { dismiss() }
                    }
                }
            }
        }
    }
}

struct ActiveDungeonSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        if let run = model.profile.currentDungeon(.daily) ?? model.profile.currentDungeon(.weekly) {
            let outcome = model.profile.dungeonProgress(run)
            Section("Dungeon") {
                NavigationLink {
                    DungeonScreen(model: model)
                } label: {
                    LabeledContent(run.cadence.title, value: outcome.won ? "Victory" : "\(outcome.cleared) floors cleared")
                }
            }
        }
    }
}
