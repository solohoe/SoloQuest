import SwiftUI

struct PrestigeScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var confirming = false
    @State private var undoing = false
    @State private var claimID = UUID()

    var body: some View {
        let profile = model.profile
        let scale = profile.progression.settings.curveScale
        let required = LevelCurve.threshold(PrestigeRules.requiredLevel, scale: scale)
        let nextRank = profile.prestigeRank + 1
        let entries = profile.prestigeEntries
        List {
            Section {
                LabeledContent("Prestige rank", value: PrestigeRules.name(profile.prestigeRank))
                LabeledContent("Character level", value: profile.characterLevel.formatted())
                LabeledContent("Lifetime level", value: profile.lifetimeLevel.formatted())
                LabeledContent("Lifetime XP", value: profile.progression.xp.formatted())
            }
            Section("Next prestige") {
                if profile.canPrestige {
                    Label("Ready to prestige", systemImage: "checkmark.seal.fill").foregroundStyle(.tint)
                } else {
                    ProgressView(value: Double(min(profile.cycleXP, required)), total: Double(max(1, required))) {
                        Text("Reach level \(PrestigeRules.requiredLevel) this cycle · \((required - profile.cycleXP).formatted()) XP to go")
                    }
                }
                LabeledContent("Rank", value: PrestigeRules.name(nextRank))
                if let cosmetic = PrestigeRules.cosmetics[nextRank].flatMap({ id in Gear.catalog.first { $0.id == id } }) {
                    LabeledContent("Reward", value: cosmetic.name)
                }
                Button("Prestige", systemImage: "arrow.counterclockwise") {
                    claimID = UUID()
                    confirming = true
                }
                .disabled(!profile.canPrestige)
            }
            Section("What changes") {
                Label("Your character level and XP bar start a new cycle at level 1.", systemImage: "arrow.counterclockwise")
                Label("Dungeons scale to your new cycle level.", systemImage: "shield")
            }
            Section("What you keep") {
                Label("Gold, items, equipment, pets, your home and the collection log", systemImage: "bag")
                Label("Skills, skill levels, achievements, records and every reward in your history", systemImage: "clock.arrow.circlepath")
                Label("Everything unlocked by your lifetime level", systemImage: "lock.open")
            }
            .foregroundStyle(.primary)
            if !entries.isEmpty {
                Section("History") {
                    ForEach(entries.reversed()) { entry in
                        let rank = (entries.firstIndex(of: entry) ?? 0) + 1
                        LabeledContent {
                            Text("Level \(entry.level)")
                        } label: {
                            Text(PrestigeRules.name(rank))
                            Text(entry.date, format: .dateTime.year().month().day())
                        }
                    }
                    if let last = entries.last, QuestDay(last.date) == QuestDay() {
                        Button("Undo today’s prestige", role: .destructive) { undoing = true }
                    }
                }
            }
            Section {
                Text("Prestige is optional and purely cosmetic. Nothing is lost, and there’s no time limit.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Prestige")
        .confirmationDialog("Begin a new cycle?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Prestige to \(PrestigeRules.name(nextRank))") {
                let id = claimID
                model.changeGame { try $0.prestige(id: id) }
            }
        } message: {
            Text("Your character level returns to 1 for the new cycle. Your gold, items, skills and history stay.")
        }
        .confirmationDialog("Undo today’s prestige?", isPresented: $undoing, titleVisibility: .visible) {
            Button("Undo prestige", role: .destructive) { model.changeGame { try $0.undoPrestige() } }
        } message: {
            Text("Your previous level returns. Any prestige cosmetic you received stays in your inventory.")
        }
    }
}
