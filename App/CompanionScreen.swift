import SwiftUI

struct PetPortrait: View {
    let species: String
    let color: String
    let stage: Int
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("rpg.animations") private var animations = true
    private var reduceMotion: Bool { systemReduceMotion || !animations }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: reduceMotion)) { context in
            Canvas { graphics, size in
                let scale = max(1, floor(min(size.width / 24, size.height / 18)))
                let left = (size.width - scale * 24) / 2
                let top = (size.height - scale * 18) / 2
                let frame = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate * 4) % 4
                func rect(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ fill: Color) {
                    let box = CGRect(x: left + CGFloat(x) * scale, y: top + CGFloat(y) * scale,
                                     width: CGFloat(width) * scale, height: CGFloat(height) * scale)
                    graphics.fill(Path(box), with: .color(fill))
                }
                let ink = pigment("night")
                let fur = pigment(color)
                let grow = max(0, min(3, stage - 1))
                let bob = frame == 1 || frame == 2 ? 1 : 0
                rect(0, 0, 24, 18, pigment("blue").opacity(0.18))
                rect(0, 14, 24, 4, pigment("green").opacity(0.30))
                let width = 6 + grow * 2
                let height = 4 + grow
                let x = 12 - width / 2
                let y = 14 - height - bob - (species == "moth" ? 3 : 0)
                switch species {
                case "moth":
                    let flap = frame % 2
                    rect(x - 2 - grow, y - 1 + flap, 3 + grow, height + 1 - flap, fur.opacity(0.75))
                    rect(x + width - 1, y - 1 + flap, 3 + grow, height + 1 - flap, fur.opacity(0.75))
                    if stage >= 3 {
                        rect(x - 1 - grow, y + 1, 1, 1, pigment("paper"))
                        rect(x + width + grow, y + 1, 1, 1, pigment("paper"))
                    }
                    rect(x + 1, y - 2, 1, 2, ink)
                    rect(x + width - 2, y - 2, 1, 2, ink)
                case "fox":
                    rect(x, y - 2, 2, 2, fur)
                    rect(x + width - 2, y - 2, 2, 2, fur)
                    rect(x + width, y + height - 2 - grow, 2 + grow, 2, stage >= 3 ? pigment("gold") : fur)
                default:
                    rect(x + width / 2 - 1, y - 2 - grow, 1, 2 + grow, pigment("green"))
                    rect(x + width / 2 - 3, y - 2 - grow, 2, 1, pigment("green"))
                    rect(x + width / 2, y - 3 - grow, 2, 1, pigment("green"))
                    if stage >= 3 { rect(x + width / 2 - 1, y - 4 - grow, 2, 2, pigment("red")) }
                }
                rect(x, y, width, height, ink)
                rect(x + 1, y + 1, width - 2, height - 1, fur)
                rect(x + 2, y + 2, 1, 1, ink)
                rect(x + width - 3, y + 2, 1, 1, ink)
                if stage >= 2 { rect(x + width / 2 - 1, y + height - 2, 2, 1, pigment("paper").opacity(0.7)) }
                if stage >= 4 {
                    let sparkle = frame % 2 == 0
                    rect(sparkle ? 3 : 20, 3, 1, 1, pigment("gold"))
                    rect(sparkle ? 19 : 4, 6, 1, 1, pigment("gold"))
                    rect(x + width / 2 - 1, y - 1, 2, 1, pigment("gold"))
                }
            }
        }
        .aspectRatio(24.0 / 18.0, contentMode: .fit)
        .accessibilityLabel(PetSpecies.find(species)?.stages[max(0, min(3, stage - 1))] ?? "Pet")
    }
}

struct CompanionScreen: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let profile = model.profile
        let pets = profile.petProgress()
        let gear = Dictionary(uniqueKeysWithValues: Gear.catalog.filter { $0.slot == .pet }.map { ($0.id, $0) })
        let owned = pets.filter { profile.game.inventory[$0.id, default: 0] > 0 }
        List {
            if let id = profile.activeCompanionID, let pet = pets.first(where: { $0.id == id }), let item = gear[id] {
                Section("Companion") {
                    PetPortrait(species: id, color: item.color, stage: pet.stage).frame(maxHeight: 180)
                    LabeledContent(pet.stageName, value: "Stage \(pet.stage) of 4")
                    bondProgress(pet)
                    Text(pet.species.traits[pet.stage - 1]).foregroundStyle(.secondary)
                }
            } else if !owned.isEmpty {
                Section {
                    Text("Choose a companion to start building bond.").foregroundStyle(.secondary)
                }
            }
            if !owned.isEmpty {
                Section("Your pets") {
                    ForEach(owned) { pet in
                        NavigationLink {
                            PetDetail(model: model, id: pet.id)
                        } label: {
                            HStack(spacing: 12) {
                                PetPortrait(species: pet.id, color: gear[pet.id]?.color ?? "green", stage: pet.stage)
                                    .frame(width: 56)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pet.stageName).font(.headline)
                                    Text(pet.id == profile.activeCompanionID ? "Companion · \(pet.bond) bond" : "\(pet.bond) bond")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            let missing = PetSpecies.all.filter { profile.game.inventory[$0.id, default: 0] == 0 }
            if !missing.isEmpty {
                Section("Find more pets") {
                    ForEach(missing) { species in
                        LabeledContent(gear[species.id]?.name ?? species.stages[0],
                                       value: gear[species.id].map(howToFind) ?? "")
                    }
                }
            }
            Section("How bond grows") {
                Text("Your active companion gains \(PetGrowth.taskBond) bond for each completed task and \(PetGrowth.focusBondPerMinute) per timed focus minute, up to \(PetGrowth.dailyFocusCap) a day.")
                Text("Manual time logs don’t count. Reopening a task removes its bond, and evolution rewards follow.")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
        .navigationTitle("Companions")
    }

    private func howToFind(_ item: Gear) -> String {
        if let price = item.price { return "\(price) gold in the shop" }
        switch item.unlock {
        case .some(.level(let level)): return "Reach level \(level)"
        case .some(.achievement): return "Complete your first task"
        default: return "Keep adventuring"
        }
    }
}

private func bondProgress(_ pet: PetProgress) -> some View {
    Group {
        if let next = pet.nextThreshold {
            let start = PetGrowth.thresholds[pet.stage - 1]
            ProgressView(value: Double(pet.bond - start), total: Double(max(1, next - start))) {
                Text("\(next - pet.bond) bond until \(pet.species.stages[pet.stage])")
            }
        } else {
            Label("Fully evolved · \(pet.bond) bond", systemImage: "sparkles")
        }
    }
}

private struct PetDetail: View {
    @ObservedObject var model: ProfileModel
    let id: String

    var body: some View {
        let profile = model.profile
        if let pet = profile.petProgress().first(where: { $0.id == id }),
           let item = Gear.catalog.first(where: { $0.id == id }) {
            let active = profile.activeCompanionID == id
            List {
                Section {
                    PetPortrait(species: id, color: item.color, stage: pet.stage).frame(maxHeight: 200)
                    LabeledContent(pet.stageName, value: "\(pet.bond) bond")
                    bondProgress(pet)
                    Button(active ? "Send to rest" : "Make companion", systemImage: active ? "moon.zzz" : "pawprint") {
                        model.changeGame { try $0.game.equip(item) }
                    }
                    if !active {
                        Text("Only your active companion gains bond.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Evolution") {
                    ForEach(1...4, id: \.self) { stage in
                        HStack(spacing: 12) {
                            PetPortrait(species: id, color: item.color, stage: stage).frame(width: 48)
                                .opacity(pet.reached[stage] == nil ? 0.35 : 1)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pet.species.stages[stage - 1]).font(.headline)
                                Text(pet.species.traits[stage - 1]).font(.caption).foregroundStyle(.secondary)
                                Text(stageStatus(pet, stage: stage)).font(.caption)
                            }
                        }
                    }
                }
            }
            .navigationTitle(item.name)
        } else {
            ContentUnavailableView("Pet unavailable", systemImage: "pawprint")
        }
    }

    private func stageStatus(_ pet: PetProgress, stage: Int) -> String {
        let reward = PetGrowth.rewards[stage - 1]
        let prize = reward.xp > 0 ? " · \(reward.xp) XP, \(reward.gold) gold" : ""
        if let day = pet.reached[stage], let date = day.date() {
            return "Reached " + date.formatted(.dateTime.month().day()) + prize
        }
        if stage == 1 { return "Becomes active when chosen as a companion" }
        return "\(PetGrowth.thresholds[stage - 1].formatted()) bond" + prize
    }
}

struct CompanionSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let profile = model.profile
        let owned = PetSpecies.all.contains { profile.game.inventory[$0.id, default: 0] > 0 }
        if owned {
            Section("Companion") {
                NavigationLink {
                    CompanionScreen(model: model)
                } label: {
                    if let id = profile.activeCompanionID, let pet = profile.petProgress().first(where: { $0.id == id }) {
                        LabeledContent(pet.stageName, value: pet.nextThreshold.map { "\($0 - pet.bond) bond to evolve" } ?? "Fully evolved")
                    } else {
                        LabeledContent("Choose a companion", value: "Pets")
                    }
                }
            }
        }
    }
}
