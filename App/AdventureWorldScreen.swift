import SwiftUI

struct AdventureWorldScreen: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let profile = model.profile
        let world = profile.worldProgress()
        List {
            if profile.game.world == nil {
                Section {
                    Label("Willow Meadow", systemImage: "leaf").font(.title3.bold())
                    Text(WorldRegion.catalog[0].description)
                    travelRules
                    Button("Begin your journey", systemImage: "figure.walk") {
                        model.changeGame { $0.beginJourney() }
                    }
                    Text("Only progress after you begin counts toward travel.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                if let current = world.current {
                    Section {
                        HStack(spacing: 12) {
                            regionBadge(current.region, state: .reached, size: 52)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Current region").font(.caption).foregroundStyle(.secondary)
                                Text(current.region.name).font(.title3.bold())
                                Text("\(world.distance.formatted()) steps traveled").font(.subheadline)
                            }
                        }
                        Text(current.region.description).foregroundStyle(.secondary)
                    }
                }
                if let next = world.next {
                    nextSection(next, world: world)
                } else {
                    Section {
                        Label("You’ve reached every region.", systemImage: "sparkles")
                    }
                }
                Section("Map") {
                    ForEach(Array(world.regions.enumerated()), id: \.element.id) { index, region in
                        NavigationLink {
                            RegionDetail(progress: region)
                        } label: {
                            mapRow(region, index: index, world: world)
                        }
                    }
                }
                travelLog(world)
                Section("How travel works") { travelRules }
            }
        }
        .navigationTitle("Adventure world")
    }

    private var travelRules: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(TravelRules.taskSteps) steps for each completed task")
            Text("\(TravelRules.focusStepsPerMinute) step per timed focus minute, up to \(TravelRules.dailyFocusCap) a day")
            Text("\(TravelRules.perfectDaySteps) bonus steps for a perfect day")
            Text("Manual time logs don’t count, and reopening a task moves you back.")
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }

    private func nextSection(_ next: RegionProgress, world: WorldProgress) -> some View {
        let previous = world.current?.region.distance ?? 0
        let span = max(1, next.region.distance - previous)
        let covered = min(span, max(0, world.distance - previous))
        return Section("Next destination") {
            Label(next.region.name, systemImage: next.region.icon).font(.headline)
            ProgressView(value: Double(covered), total: Double(span)) {
                Text(next.distanceMet ? "Distance reached" : "\(next.region.distance - world.distance) steps to go")
            }
            if next.region.gate != .none {
                Label(next.region.gate.summary, systemImage: next.gateMet ? "checkmark.seal.fill" : "lock")
                    .foregroundStyle(next.gateMet ? Color.accentColor : Color.secondary)
            }
            if next.distanceMet && !next.gateMet {
                Text("The road is blocked until you meet this requirement.").font(.footnote).foregroundStyle(.secondary)
            }
            LabeledContent("Arrival reward", value: "\(next.region.reward.xp) XP · \(next.region.reward.gold) gold")
        }
    }

    private enum NodeState { case reached, next, ahead }

    private func mapRow(_ region: RegionProgress, index: Int, world: WorldProgress) -> some View {
        let state: NodeState = region.reached ? .reached : region.id == world.next?.id ? .next : .ahead
        return HStack(spacing: 12) {
            VStack(spacing: 0) {
                Rectangle().fill(index == 0 ? Color.clear : connector(state)).frame(width: 3, height: 10)
                regionBadge(region.region, state: state, size: 36)
                Rectangle().fill(index == world.regions.count - 1 ? Color.clear : connector(state)).frame(width: 3, height: 10)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(region.region.name).font(.headline).foregroundStyle(state == .ahead ? Color.secondary : Color.primary)
                Text(region.reached ? "Reached" : "\(region.region.distance.formatted()) steps · \(region.region.gate.summary)")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func connector(_ state: NodeState) -> Color {
        state == .reached ? Color.accentColor : Color.secondary.opacity(0.3)
    }

    private func regionBadge(_ region: WorldRegion, state: NodeState, size: CGFloat) -> some View {
        ZStack {
            Circle().fill(state == .reached ? Color.accentColor : Color.secondary.opacity(0.15))
            if state == .next { Circle().strokeBorder(Color.accentColor, lineWidth: 2) }
            Image(systemName: state == .ahead ? "lock" : region.icon)
                .font(.system(size: size * 0.42))
                .foregroundStyle(state == .reached ? Color.white : state == .next ? Color.accentColor : Color.secondary)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func travelLog(_ world: WorldProgress) -> some View {
        let recent = world.log.sorted { $0.key > $1.key }.prefix(7)
        if !recent.isEmpty {
            Section("Recent travel") {
                ForEach(Array(recent), id: \.key) { day, steps in
                    LabeledContent(day.date()?.formatted(.dateTime.weekday().month().day()) ?? day.widgetKey,
                                   value: "\(steps) steps")
                }
            }
        }
    }
}

private struct RegionDetail: View {
    let progress: RegionProgress

    var body: some View {
        let region = progress.region
        let keepsake = region.keepsake.flatMap { id in Gear.catalog.first { $0.id == id } }
        List {
            Section {
                Label(region.name, systemImage: region.icon).font(.title3.bold())
                Text(region.description)
            }
            Section("Route") {
                LabeledContent("Distance from camp", value: "\(region.distance.formatted()) steps")
                LabeledContent("Requirement", value: region.gate.summary)
                if let day = progress.reachedOn, let date = day.date() {
                    LabeledContent("Reached") { Text(date, format: .dateTime.year().month().day()) }
                } else {
                    LabeledContent("Status", value: progress.distanceMet ? "Waiting on requirement" : "Ahead")
                }
            }
            if region.reward.xp > 0 || region.reward.gold > 0 || keepsake != nil {
                Section("Arrival rewards") {
                    if region.reward.xp > 0 || region.reward.gold > 0 {
                        LabeledContent("Reward", value: "\(region.reward.xp) XP · \(region.reward.gold) gold")
                    }
                    if let keepsake { LabeledContent("Keepsake", value: keepsake.name) }
                }
            }
        }
        .navigationTitle(region.name)
    }
}

struct WorldSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        if model.profile.game.world != nil {
            let world = model.profile.worldProgress()
            Section("Adventure") {
                NavigationLink {
                    AdventureWorldScreen(model: model)
                } label: {
                    if let next = world.next {
                        LabeledContent(world.current?.region.name ?? "On the road",
                                       value: next.distanceMet ? next.region.gate.summary
                                           : "\(next.region.distance - world.distance) steps to \(next.region.name)")
                    } else {
                        LabeledContent("Adventure world", value: "All regions reached")
                    }
                }
            }
        }
    }
}
