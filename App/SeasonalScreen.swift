import SwiftUI

struct SeasonalScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var buying: Gear?

    var body: some View {
        TimelineView(.everyMinute) { context in
            let profile = model.profile
            let settings = profile.seasonSettings
            let window = profile.currentSeason(now: context.date)
            let progress = profile.seasonProgress(window)
            List {
                Section {
                    Toggle("Show the seasonal catalog", isOn: Binding(
                        get: { settings.enabled },
                        set: { value in model.changeGame { $0.game.seasonSettings = SeasonSettings(enabled: value, southernHemisphere: settings.southernHemisphere) } }
                    ))
                    Toggle("Southern Hemisphere seasons", isOn: Binding(
                        get: { settings.southernHemisphere },
                        set: { value in model.changeGame { $0.game.seasonSettings = SeasonSettings(enabled: settings.enabled, southernHemisphere: value) } }
                    ))
                    Text("Seasonal items return every year, and anything you earn stays yours.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if settings.enabled {
                    current(window, progress: progress, profile: profile, now: context.date)
                    Section("Other seasons") {
                        ForEach(Season.allCases.filter { $0 != window.season }) { season in
                            let owned = (season.shop.map { $0.gear } + [season.keepsake]).filter { profile.game.inventory[$0, default: 0] > 0 }.count
                            LabeledContent {
                                Text("\(owned) of 4 owned")
                            } label: {
                                Label(season.title, systemImage: season.icon)
                                Text(season.shop.compactMap { id in Gear.catalog.first { $0.id == id.gear }?.name }.joined(separator: " · "))
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Seasons")
        .confirmationDialog("Buy \(buying?.name ?? "item")?", isPresented: Binding(
            get: { buying != nil }, set: { if !$0 { buying = nil } }
        ), titleVisibility: .visible, presenting: buying) { item in
            let price = Season.owning(item.id)?.shop.first { $0.gear == item.id }?.price ?? 0
            Button("Buy for \(price) gold") {
                let receipt = UUID()
                model.changeGame { try $0.buySeasonal(item.id, receipt: receipt) }
            }
        }
    }

    @ViewBuilder
    private func current(_ window: SeasonWindow, progress: SeasonProgress, profile: Profile, now: Date) -> some View {
        let daysLeft = max(0, QuestDay(now).distance(to: window.last) ?? 0) + 1
        Section {
            Label("\(window.season.title) season", systemImage: window.season.icon).font(.title3.bold())
            if let first = window.first.date(), let last = window.last.date() {
                LabeledContent("Dates") {
                    Text("\(first.formatted(.dateTime.month().day())) – \(last.formatted(.dateTime.month().day()))")
                }
            }
            LabeledContent("Days left", value: daysLeft.formatted())
        }
        Section("Season challenge") {
            ProgressView(value: Double(min(progress.tasks, SeasonChallenge.tasks)), total: Double(SeasonChallenge.tasks)) {
                Text("\(min(progress.tasks, SeasonChallenge.tasks)) of \(SeasonChallenge.tasks) tasks")
            }
            ProgressView(value: Double(min(progress.focusMinutes, SeasonChallenge.focusMinutes)),
                         total: Double(SeasonChallenge.focusMinutes)) {
                Text("\(min(progress.focusMinutes, SeasonChallenge.focusMinutes)) of \(SeasonChallenge.focusMinutes) timed focus minutes")
            }
            let keepsake = Gear.catalog.first { $0.id == window.season.keepsake }?.name ?? "Keepsake"
            LabeledContent(progress.complete ? "Complete" : "Reward",
                           value: "\(keepsake) · \(SeasonChallenge.reward.xp) XP · \(SeasonChallenge.reward.gold) gold")
        }
        Section("\(window.season.title) catalog") {
            LabeledContent("Available gold", value: profile.availableGold.formatted())
            ForEach(window.season.shop.map { $0.gear }, id: \.self) { gearID in
                let price = window.season.shop.first { $0.gear == gearID }?.price ?? 0
                if let item = Gear.catalog.first(where: { $0.id == gearID }) {
                    let owned = profile.game.inventory[item.id, default: 0] > 0
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.headline)
                            Text(item.rarity.rawValue.capitalized + " " + item.slot.title.lowercased())
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if owned {
                            Text("Owned").foregroundStyle(.secondary)
                        } else {
                            Button("\(price) gold") { buying = item }
                                .buttonStyle(.bordered)
                                .disabled(profile.availableGold < price)
                        }
                    }
                }
            }
        }
    }
}

struct SeasonSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let profile = model.profile
        if profile.seasonSettings.enabled {
            let window = profile.currentSeason()
            let progress = profile.seasonProgress(window)
            Section("Season") {
                NavigationLink {
                    SeasonalScreen(model: model)
                } label: {
                    LabeledContent {
                        Text(progress.complete ? "Challenge complete" : "\(min(progress.tasks, SeasonChallenge.tasks))/\(SeasonChallenge.tasks) tasks")
                    } label: {
                        Label("\(window.season.title) season", systemImage: window.season.icon)
                    }
                }
            }
        }
    }
}
