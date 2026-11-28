import Foundation

enum CollectionCategory: String, CaseIterable, Identifiable {
    case gear, keepsakes, pets, decor, regions, achievements
    var id: Self { self }

    var title: String {
        switch self {
        case .gear: "Gear"
        case .keepsakes: "Keepsakes"
        case .pets: "Pet stages"
        case .decor: "Decorations"
        case .regions: "World regions"
        case .achievements: "Achievements"
        }
    }

    var icon: String {
        switch self {
        case .gear: "shield"
        case .keepsakes: "sparkle"
        case .pets: "pawprint"
        case .decor: "house"
        case .regions: "map"
        case .achievements: "rosette"
        }
    }
}

struct CollectionEntry: Identifiable, Equatable {
    var id: String
    var category: CollectionCategory
    var name: String
    var icon: String
    var hint: String
    var found: Date?
    var hidden = false
}

/// Completion rewards are keyed by threshold, and the log is permanent, so each pays once.
enum CollectionMilestones {
    static let percents = [25, 50, 75, 100]
    static let rewards = [Reward(xp: 200, gold: 50), Reward(xp: 500, gold: 150),
                          Reward(xp: 1_000, gold: 300), Reward(xp: 2_500, gold: 800)]
    static func grantID(_ percent: Int) -> String { "collection-\(percent)" }
}

private func slotSymbol(_ slot: GearSlot) -> String {
    switch slot {
    case .weapon: "bolt"
    case .helmet: "crown"
    case .boots: "shoe"
    case .shield: "shield"
    case .pet: "pawprint"
    case .background: "mountain.2"
    case .collectible: "sparkle"
    default: "tshirt"
    }
}

extension Profile {
    /// Collectible items that are currently satisfied, with the earliest date known for each.
    func currentCollection(now: Date = .now) -> [String: Date] {
        var found: [String: Date] = [:]
        let receipts = Dictionary(grouping: game.purchases, by: \.itemID).mapValues { $0.map(\.date).min() ?? now }
        for item in Gear.catalog where !item.slot.consumable && item.slot != .pet && game.inventory[item.id, default: 0] > 0 {
            found["gear:" + item.id] = receipts[item.id] ?? now
        }
        for decor in HomeDecor.catalog where ownedDecor(decor) > 0 {
            found["decor:" + decor.id] = receipts[decor.inventoryID] ?? now
        }
        for pet in petProgress() {
            for (stage, day) in pet.reached {
                found["pet:\(pet.id):\(stage)"] = day.date() ?? now
            }
        }
        if game.world != nil {
            for region in worldProgress().regions {
                if let day = region.reachedOn { found["region:" + region.id] = day.date() ?? now }
            }
        }
        for rule in AchievementRule.builtIn {
            if let unlock = game.unlocked[rule.id] { found["achievement:" + rule.id] = unlock.date }
        }
        return found
    }

    func collectionEntries() -> [CollectionEntry] {
        let log = game.collectionLog ?? [:]
        let current = currentCollection()
        func date(_ id: String) -> Date? { log[id] ?? current[id] }
        var entries: [CollectionEntry] = []
        for item in Gear.catalog where !item.slot.consumable && item.slot != .pet {
            let id = "gear:" + item.id
            entries.append(CollectionEntry(id: id, category: item.slot == .collectible ? .keepsakes : .gear, name: item.name,
                                           icon: slotSymbol(item.slot), hint: gearHint(item), found: date(id)))
        }
        for species in PetSpecies.all {
            for (index, name) in species.stages.enumerated() {
                let id = "pet:\(species.id):\(index + 1)"
                let hint = index == 0 ? "Find this pet and choose it as a companion"
                    : "\(PetGrowth.thresholds[index].formatted()) companion bond"
                entries.append(CollectionEntry(id: id, category: .pets, name: name, icon: "pawprint", hint: hint, found: date(id)))
            }
        }
        for decor in HomeDecor.catalog {
            let id = "decor:" + decor.id
            let hint: String
            switch decor.unlock {
            case .some(.achievement(let rule)): hint = "Earn " + (AchievementRule.builtIn.first { $0.id == rule }?.name ?? "an achievement")
            case .some(.region(let region)): hint = "Reach " + (WorldRegion.catalog.first { $0.id == region }?.name ?? "a region")
            case .some(.level(let level)): hint = "Level \(level), then \(decor.price ?? 0) gold"
            case nil: hint = "\(decor.price ?? 0) gold"
            }
            entries.append(CollectionEntry(id: id, category: .decor, name: decor.name, icon: decor.icon, hint: hint, found: date(id)))
        }
        for region in WorldRegion.catalog {
            let id = "region:" + region.id
            let hint = region.distance == 0 ? "Begin your journey" : "\(region.distance.formatted()) steps · \(region.gate.summary)"
            entries.append(CollectionEntry(id: id, category: .regions, name: region.name, icon: region.icon, hint: hint, found: date(id)))
        }
        for rule in AchievementRule.builtIn {
            let id = "achievement:" + rule.id
            entries.append(CollectionEntry(id: id, category: .achievements, name: rule.name, icon: rule.icon,
                                           hint: "\(rule.metric.title): \(rule.target.formatted())",
                                           found: date(id), hidden: rule.hidden))
        }
        return entries
    }

    private func gearHint(_ item: Gear) -> String {
        if let price = item.price { return "Shop · \(price) gold" }
        switch item.unlock {
        case .some(.level(let level)): return "Reach character level \(level)"
        case .some(.quests(let count)): return "Complete \(count) tasks"
        case .some(.boss): return "Win a boss battle"
        case .some(.achievement(let id)): return "Earn " + (AchievementRule.builtIn.first { $0.id == id }?.name ?? "an achievement")
        case .some(.skill): return "Reach level 99 in a skill"
        case nil:
            if item.id == "dungeon-charm" { return "Win a dungeon" }
            if let season = Season.owning(item.id) {
                return season.title + (season.keepsake == item.id ? " challenge" : " catalog")
            }
            if let rank = PrestigeRules.cosmetics.first(where: { $0.value == item.id })?.key {
                return "Reach prestige rank \(PrestigeRules.name(rank))"
            }
            if let region = WorldRegion.catalog.first(where: { $0.keepsake == item.id }) { return "Reach " + region.name }
            return "Found while adventuring"
        }
    }

    /// Records newly satisfied items once, then pays completion milestones from the permanent log.
    mutating func reconcileCollectionLog(now: Date = .now) {
        var log = game.collectionLog ?? [:]
        for (id, date) in currentCollection(now: now) where log[id] == nil { log[id] = min(date, now) }
        game.collectionLog = log
        let entries = Set(collectionEntries().map(\.id))
        let dates = log.filter { entries.contains($0.key) }.values.sorted()
        guard !entries.isEmpty else { return }
        for (index, percent) in CollectionMilestones.percents.enumerated() {
            let needed = (entries.count * percent + 99) / 100
            let id = CollectionMilestones.grantID(percent)
            // A milestone stays earned when the catalog grows, so new items never take back a reward.
            if let earned = progression.ledger.first(where: { $0.id == id }) {
                progression.putGameGrant(id: id, title: earned.title, reward: earned.reward, day: earned.day)
                continue
            }
            guard dates.count >= needed, needed > 0 else { continue }
            progression.putGameGrant(id: id, title: "Collection \(percent)%",
                                     reward: CollectionMilestones.rewards[index], day: QuestDay(dates[needed - 1]))
        }
    }
}
