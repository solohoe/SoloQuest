import SwiftUI

extension Profile {
    var equippedGear: [GearSlot: Gear] {
        let byID = Dictionary(uniqueKeysWithValues: Gear.all(skills: progression.skills).map { ($0.id, $0) })
        return game.equipped.compactMapValues { byID[$0] }
    }

    var rankTitle: String {
        let prefix = prestigeRank > 0 ? PrestigeRules.name(prestigeRank) + " " : ""
        return prefix + cycleRankTitle
    }

    private var cycleRankTitle: String {
        switch characterLevel {
        case 99: "Master"
        case 75...: "Legend"
        case 50...: "Champion"
        case 25...: "Warrior"
        case 10...: "Adventurer"
        default: "Beginner"
        }
    }
}

struct LiveCharacterPortrait: View {
    let profile: Profile
    @State private var reaction: PortraitPose?

    var body: some View {
        CharacterStage(appearance: profile.game.appearance, gear: profile.equippedGear,
                       motion: CharacterMotion(currentPose), petID: profile.activeCompanionID,
                       petStage: profile.activePetStage)
            .frame(height: 320)
            .clipShape(.rect(cornerRadius: 12))
            .onChange(of: profile.progression.health) { previous, current in
                if profile.survivalEnabled {
                    if previous == 0 && current > 0 { reaction = .reviving }
                    else if current > previous && currentPose != .reviving { reaction = .eating }
                }
            }
            .onChange(of: profile.characterLevel) { previous, current in
                if current > previous && reaction != .reviving { reaction = .leveling }
            }
            .onChange(of: profile.achievementStats.completed) { previous, current in
                if current > previous && reaction == nil { reaction = .celebrating }
            }
            .task(id: reaction) {
                guard reaction != nil else { return }
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { reaction = nil }
            }
    }

    private var currentPose: PortraitPose {
        if let reaction { return reaction }
        if profile.survivalEnabled && profile.progression.health == 0 { return .weakened }
        if profile.study.active?.phase == .focus && profile.study.active?.runningSince != nil { return .studying }
        if profile.progression.restThrough.map({ $0 >= QuestDay() }) == true { return .sleeping }
        return .idle
    }
}

struct CharacterScreen: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        List {
            Section {
                LiveCharacterPortrait(profile: model.profile)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                LabeledContent(model.profile.displayName, value: model.profile.rankTitle)
            }
            ProgressionSummary(model: model)
            RealRewardSummary(model: model)
            NewRecordSummary(model: model)
            ActiveDungeonSummary(model: model)
            ActiveBossSummary(profile: model.profile)
            WorldSummary(model: model)
            CompanionSummary(model: model)
            SeasonSummary(model: model)
            Section("Character") {
                NavigationLink("Appearance") { AppearanceScreen(model: model) }
                NavigationLink("Equipment") { EquipmentScreen(model: model) }
                NavigationLink("Inventory") { GearCollectionScreen(model: model, shopping: false) }
                NavigationLink("Shop") { GearCollectionScreen(model: model, shopping: true) }
                NavigationLink("Companions") { CompanionScreen(model: model) }
                NavigationLink("Your home") { HomeScreen(model: model) }
            }
            Section("Adventure") {
                NavigationLink("Dungeons") { DungeonScreen(model: model) }
                NavigationLink("Boss battles") { BossScreen(model: model) }
                NavigationLink("Adventure world") { AdventureWorldScreen(model: model) }
                NavigationLink("Seasons") { SeasonalScreen(model: model) }
            }
            Section("Progress") {
                NavigationLink("Achievements") { AchievementScreen(model: model) }
                NavigationLink("Personal records") { PersonalRecordsScreen(model: model) }
                CollectionSummary(model: model)
                NavigationLink("Real-life rewards") { RealRewardScreen(model: model) }
                NavigationLink("Prestige") { PrestigeScreen(model: model) }
            }
        }
        .navigationTitle("Character")
    }
}

private struct AppearanceScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft = Appearance()
    @State private var motion: CharacterMotion = .idle
    @State private var preview = true

    var body: some View {
        Form {
            Section {
                CharacterStage(appearance: draft, gear: preview ? model.profile.equippedGear : [:], motion: motion)
                    .frame(height: 300)
                    .listRowInsets(EdgeInsets())
                Picker("Animation", selection: $motion) {
                    ForEach(CharacterMotion.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Show equipment", isOn: $preview)
            }
            Section("Appearance") {
                options("Skin tone", values: ["paper", "honey", "olive", "umber", "ebony"], choice: $draft.skin)
                options("Hair color", values: ["brown", "night", "red", "gold", "grey", "white"], choice: $draft.hair)
                options("Hair style", values: ["Short", "Long", "Tuft", "Ponytail", "Bald"], choice: $draft.hairstyle)
                Picker("Facial hair", selection: Binding(get: { draft.beard ?? "None" },
                                                         set: { draft.beard = $0 == "None" ? nil : $0 })) {
                    ForEach(["None", "Moustache", "Goatee", "Full beard"], id: \.self) { Text($0).tag($0) }
                }
                options("Clothing color", values: ["green", "blue", "purple", "red", "gold", "brown"], choice: $draft.clothes)
                Picker("Class", selection: $draft.role) {
                    ForEach(CharacterClass.allCases) { Text($0.rawValue.capitalized).tag($0) }
                }
                .disabled(model.profile.lifetimeLevel < 10)
                if model.profile.lifetimeLevel < 10 {
                    Text("Classes unlock at level 10.").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Appearance")
        .onAppear { draft = model.profile.game.appearance }
        .toolbar {
            Button("Save") {
                model.changeGame { profile in
                    if draft.role != profile.game.appearance.role && profile.lifetimeLevel < 10 { throw GameError.classLevel }
                    profile.game.appearance = draft
                }
            }
            .disabled(draft == model.profile.game.appearance)
        }
    }

    private func options(_ title: String, values: [String], choice: Binding<String>) -> some View {
        Picker(title, selection: choice) {
            ForEach(values, id: \.self) { Text($0.capitalized).tag($0) }
        }
    }
}

private struct EquipmentScreen: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        List {
            LiveCharacterPortrait(profile: model.profile)
                .listRowInsets(EdgeInsets())
            ForEach(GearSlot.allCases.filter(\.equippable)) { slot in
                if let gear = model.profile.equippedGear[slot] {
                    NavigationLink {
                        GearDetailScreen(model: model, item: gear)
                    } label: {
                        LabeledContent(slot.title, value: gear.name)
                    }
                } else {
                    LabeledContent(slot.title, value: "Empty")
                }
            }
        }
        .navigationTitle("Equipment")
    }
}

private struct GearCollectionScreen: View {
    @ObservedObject var model: ProfileModel
    let shopping: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showLocked = false

    var body: some View {
        let profile = model.profile
        let items = Gear.all(skills: profile.progression.skills).filter {
            shopping ? $0.price != nil : showLocked || profile.game.inventory[$0.id, default: 0] > 0
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if shopping {
                    LabeledContent("Available gold", value: profile.availableGold.formatted())
                    if profile.goldOwed > 0 {
                        Text("\(profile.goldOwed) gold will be covered by future rewards.").foregroundStyle(.secondary)
                    }
                } else {
                    Toggle("Show locked items", isOn: $showLocked)
                }
                if items.isEmpty { Text("Your inventory is empty.").foregroundStyle(.secondary) }
                LazyVGrid(columns: [GridItem(dynamicTypeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                    ForEach(items) { item in
                        NavigationLink {
                            GearDetailScreen(model: model, item: item)
                        } label: {
                            gearTile(item, profile: profile)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }.padding()
        }
        .navigationTitle(shopping ? "Shop" : "Inventory")
    }

    private func gearTile(_ item: Gear, profile: Profile) -> some View {
        let owned = profile.game.inventory[item.id, default: 0]
        return VStack(alignment: .leading, spacing: 8) {
            Image(systemName: gearIcon(item.slot))
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(item.name).font(.headline)
            Text(item.rarity.rawValue.capitalized).font(.caption).foregroundStyle(.secondary)
            if shopping, let price = item.price {
                let locked = (item.minimumLevel ?? 0) > profile.lifetimeLevel
                Text(owned > 0 && !item.slot.consumable ? "Owned" : locked ? "Level \(item.minimumLevel ?? 0)" : "\(price) gold")
                    .font(.subheadline)
                    .foregroundStyle(locked && owned == 0 ? Color.secondary : Color.primary)
            } else {
                Text(owned > 0 ? "Owned: \(owned)" : "Locked").font(.subheadline)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private struct GearDetailScreen: View {
    @ObservedObject var model: ProfileModel
    let item: Gear
    @State private var confirming = false

    var body: some View {
        let profile = model.profile
        let owned = profile.game.inventory[item.id, default: 0]
        let previewGear = item.slot.equippable ? profile.equippedGear.merging([item.slot: item]) { _, new in new } : profile.equippedGear
        List {
            if item.slot.equippable {
                CharacterStage(appearance: profile.game.appearance, gear: previewGear)
                    .frame(height: 280)
                    .listRowInsets(EdgeInsets())
            }
            Section {
                Label(item.rarity.rawValue.capitalized + " " + item.slot.title.lowercased(), systemImage: gearIcon(item.slot))
                Text(item.description)
                LabeledContent("Owned", value: owned.formatted())
                if owned == 0, let unlock = item.unlock {
                    Text(requirement(unlock)).foregroundStyle(.secondary)
                }
            }
            if item.slot.equippable && owned > 0 {
                Button(profile.game.equipped[item.slot] == item.id ? "Unequip" : "Equip") {
                    model.changeGame { try $0.game.equip(item) }
                }
            }
            if item.slot.consumable && owned > 0 {
                Button("Use item") { model.changeGame { try $0.useGear(item) } }
            }
            if let price = item.price, owned == 0 || item.slot.consumable {
                if let level = item.minimumLevel, profile.lifetimeLevel < level {
                    Label("Available at level \(level)", systemImage: "lock").foregroundStyle(.secondary)
                } else {
                    Button("Buy for \(price) gold") { confirming = true }
                        .disabled(profile.availableGold < price)
                }
            }
        }
        .navigationTitle(item.name)
        .confirmationDialog("Buy \(item.name)?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Buy") {
                let id = UUID()
                model.changeGame { try $0.buyGear(item, id: id) }
            }
        }
    }

    private func requirement(_ unlock: GearUnlock) -> String {
        switch unlock {
        case .level(let level): "Reach character level \(level)."
        case .quests(let count): "Complete \(count) quests."
        case .boss: "Win a boss battle."
        case .achievement: "Unlock its associated achievement."
        case .skill: "Reach level 99 in the skill."
        }
    }
}

private func gearIcon(_ slot: GearSlot) -> String {
    switch slot {
    case .weapon: "bolt"
    case .helmet: "crown"
    case .chest, .cape, .legs, .gloves: "tshirt"
    case .boots: "shoe"
    case .shield: "shield"
    case .pet: "pawprint"
    case .background: "mountain.2"
    case .food: "fork.knife"
    case .potion: "drop"
    default: "sparkle"
    }
}
