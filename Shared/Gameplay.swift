import Foundation

enum GearSlot: String, Codable, CaseIterable, Identifiable {
    case weapon, helmet, chest, legs, boots, gloves, shield, cape, accessory, pet, background, collectible, food, potion
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var consumable: Bool { self == .food || self == .potion }
    var equippable: Bool { !consumable && self != .collectible }
}

enum GearRarity: String, Codable {
    case common, uncommon, rare, epic, legendary, mythic
}

enum GearUnlock {
    case level(Int), quests(Int), boss, achievement(String), skill(UUID)
}

struct Gear: Identifiable {
    let id: String
    let name: String
    let slot: GearSlot
    let rarity: GearRarity
    let color: String
    let description: String
    let price: Int?
    let unlock: GearUnlock?
    var healing = 0
    /// Lifetime level needed before a shop item can be bought.
    var minimumLevel: Int?
    /// The 3D model style, such as sword, bow or platebody. Nil uses the slot's default look.
    var style: String?

    static let catalog: [Gear] = handcrafted + GearSets.generated

    private static let handcrafted: [Gear] = [
        .init(id: "ironblade", name: "Iron Trailblade", slot: .weapon, rarity: .uncommon, color: "blue",
              description: "A cool steel blade for long journeys.", price: nil, unlock: .level(5)),
        .init(id: "reedcap", name: "Reed Cap", slot: .helmet, rarity: .common, color: "green",
              description: "A woven cap from the river market.", price: 35, unlock: nil),
        .init(id: "sunmail", name: "Sunmail", slot: .chest, rarity: .rare, color: "gold",
              description: "Gold-threaded armor for a seasoned adventurer.", price: nil, unlock: .level(20)),
        .init(id: "dusklegs", name: "Dusk Trousers", slot: .legs, rarity: .common, color: "purple",
              description: "Travel trousers dyed at dusk.", price: 45, unlock: nil),
        .init(id: "trailboots", name: "Trail Boots", slot: .boots, rarity: .common, color: "brown",
              description: "Sturdy boots for long walks.", price: 30, unlock: nil),
        .init(id: "embergloves", name: "Ember Gloves", slot: .gloves, rarity: .rare, color: "red",
              description: "Gloves lined in ember-colored cloth.", price: 100, unlock: nil),
        .init(id: "oathshield", name: "Oath Shield", slot: .shield, rarity: .epic, color: "gold",
              description: "A shield earned by completing a boss battle.", price: nil, unlock: .boss),
        .init(id: "violetcape", name: "Violet Cape", slot: .cape, rarity: .legendary, color: "purple",
              description: "The cape of a veteran adventurer.", price: nil, unlock: .level(75)),
        .init(id: "pin", name: "Trail Pin", slot: .accessory, rarity: .uncommon, color: "gold",
              description: "A bright pin awarded after ten quests.", price: nil, unlock: .quests(10)),
        .init(id: "moth", name: "Lantern Moth", slot: .pet, rarity: .epic, color: "gold",
              description: "A small companion with luminous wings.", price: nil, unlock: .level(30)),
        .init(id: "sprout", name: "Seedling Sprout", slot: .pet, rarity: .common, color: "green",
              description: "A starter companion earned with your first completed quest.", price: nil,
              unlock: .achievement("first")),
        .init(id: "fox", name: "Pocket Fox", slot: .pet, rarity: .uncommon, color: "red",
              description: "A fox that keeps close on the trail.", price: 125, unlock: nil),
        .init(id: "meadow", name: "Twilight Meadow", slot: .background, rarity: .epic, color: "purple",
              description: "A quiet sky for your resting place.", price: nil, unlock: .level(40)),
        .init(id: "camp", name: "Camp at Dawn", slot: .background, rarity: .common, color: "red",
              description: "A warm sunrise behind your camp.", price: 90, unlock: nil),
        .init(id: "dungeon-charm", name: "Lantern Sigil", slot: .collectible, rarity: .rare, color: "gold",
              description: "A keepsake from your first daily or weekly dungeon victory.", price: nil, unlock: nil),
        .init(id: "river-lantern", name: "River Lantern", slot: .collectible, rarity: .uncommon, color: "blue",
              description: "A floating lantern from the River Market.", price: nil, unlock: nil),
        .init(id: "whisper-acorn", name: "Whisper Acorn", slot: .collectible, rarity: .uncommon, color: "green",
              description: "An acorn that hums softly, found in the Whispering Forest.", price: nil, unlock: nil),
        .init(id: "amber-shard", name: "Amber Shard", slot: .collectible, rarity: .rare, color: "gold",
              description: "A warm shard of stone from the Amber Cliffs.", price: nil, unlock: nil),
        .init(id: "mist-feather", name: "Mist Feather", slot: .collectible, rarity: .rare, color: "purple",
              description: "A silver feather carried over Mistpeak Pass.", price: nil, unlock: nil),
        .init(id: "vault-skyline", name: "Vault Skyline", slot: .background, rarity: .epic, color: "night",
              description: "The lantern-lit sky above the Lantern Vault.", price: nil, unlock: nil),
        .init(id: "starfall-sky", name: "Starfall Sky", slot: .background, rarity: .legendary, color: "purple",
              description: "The view from Starfall Summit.", price: nil, unlock: nil),
        .init(id: "laurel-bronze", name: "Bronze Laurel", slot: .accessory, rarity: .uncommon, color: "brown",
              description: "Worn by adventurers who chose to begin again.", price: nil, unlock: nil),
        .init(id: "laurel-silver", name: "Silver Laurel", slot: .accessory, rarity: .rare, color: "paper",
              description: "A second prestige, polished bright.", price: nil, unlock: nil),
        .init(id: "laurel-gold", name: "Gold Laurel", slot: .accessory, rarity: .epic, color: "gold",
              description: "A third prestige, earned through long practice.", price: nil, unlock: nil),
        .init(id: "laurel-platinum", name: "Platinum Laurel", slot: .accessory, rarity: .legendary, color: "purple",
              description: "A fourth prestige, rare among adventurers.", price: nil, unlock: nil),
        .init(id: "starlit-mantle", name: "Starlit Mantle", slot: .cape, rarity: .mythic, color: "night",
              description: "A mantle of night sky for a fifth prestige.", price: nil, unlock: nil),
        .init(id: "blossom-crown", name: "Blossom Crown", slot: .helmet, rarity: .uncommon, color: "red",
              description: "A ring of spring blossoms.", price: nil, unlock: nil),
        .init(id: "petal-cape", name: "Petal Cape", slot: .cape, rarity: .rare, color: "purple",
              description: "A light cape scattered with petals.", price: nil, unlock: nil),
        .init(id: "spring-meadow", name: "Spring Meadow", slot: .background, rarity: .epic, color: "green",
              description: "Fresh green hills after spring rain.", price: nil, unlock: nil),
        .init(id: "seedling-charm", name: "Seedling Charm", slot: .collectible, rarity: .rare, color: "green",
              description: "Earned by finishing a spring challenge.", price: nil, unlock: nil),
        .init(id: "sun-hat", name: "Sun Hat", slot: .helmet, rarity: .uncommon, color: "gold",
              description: "A wide hat for bright summer days.", price: nil, unlock: nil),
        .init(id: "tide-cape", name: "Tide Cape", slot: .cape, rarity: .rare, color: "blue",
              description: "A cape the color of summer tides.", price: nil, unlock: nil),
        .init(id: "summer-shore", name: "Summer Shore", slot: .background, rarity: .epic, color: "gold",
              description: "Warm sand under a long summer evening.", price: nil, unlock: nil),
        .init(id: "sea-glass", name: "Sea Glass", slot: .collectible, rarity: .rare, color: "blue",
              description: "Earned by finishing a summer challenge.", price: nil, unlock: nil),
        .init(id: "harvest-crown", name: "Harvest Crown", slot: .helmet, rarity: .uncommon, color: "brown",
              description: "Woven wheat from the autumn harvest.", price: nil, unlock: nil),
        .init(id: "maple-cape", name: "Maple Cape", slot: .cape, rarity: .rare, color: "red",
              description: "Deep red like autumn maples.", price: nil, unlock: nil),
        .init(id: "autumn-grove", name: "Autumn Grove", slot: .background, rarity: .epic, color: "honey",
              description: "Golden trees in the autumn light.", price: nil, unlock: nil),
        .init(id: "golden-leaf", name: "Golden Leaf", slot: .collectible, rarity: .rare, color: "gold",
              description: "Earned by finishing an autumn challenge.", price: nil, unlock: nil),
        .init(id: "frost-hood", name: "Frost Hood", slot: .helmet, rarity: .uncommon, color: "paper",
              description: "A soft hood for winter mornings.", price: nil, unlock: nil),
        .init(id: "aurora-cape", name: "Aurora Cape", slot: .cape, rarity: .rare, color: "purple",
              description: "Shimmers like a winter aurora.", price: nil, unlock: nil),
        .init(id: "winter-night", name: "Winter Night", slot: .background, rarity: .epic, color: "night",
              description: "A clear sky on the longest night.", price: nil, unlock: nil),
        .init(id: "snow-globe", name: "Snow Globe", slot: .collectible, rarity: .rare, color: "paper",
              description: "Earned by finishing a winter challenge.", price: nil, unlock: nil),
        .init(id: "starstone", name: "Starstone", slot: .collectible, rarity: .rare, color: "blue",
              description: "A small keepsake earned with your first focus session.", price: nil, unlock: .achievement("focus")),
        .init(id: "carving", name: "River Carving", slot: .collectible, rarity: .uncommon, color: "brown",
              description: "A polished keepsake from the river market.", price: 60, unlock: nil),
        .init(id: "masterrobe", name: "Starlight Mantle", slot: .chest, rarity: .legendary, color: "purple",
              description: "A master outfit woven with silver thread.", price: nil, unlock: .level(90)),
        .init(id: "maxcape", name: "Max Cape", slot: .cape, rarity: .mythic, color: "gold",
              description: "Earned by mastering every active skill.", price: nil, unlock: .achievement("max")),
        .init(id: "moonward", name: "Moonward", slot: .shield, rarity: .rare, color: "blue",
              description: "A reflective shield for a veteran explorer.", price: nil, unlock: .level(50)),
        .init(id: "stew", name: "Trail Stew", slot: .food, rarity: .common, color: "brown",
              description: "Restores 20 HP when character health is enabled.", price: 25, unlock: nil, healing: 20),
        .init(id: "tonic", name: "Recovery Tonic", slot: .potion, rarity: .rare, color: "red",
              description: "Restores 50 HP when character health is enabled.", price: 60, unlock: nil, healing: 50)
    ]

    static func all(skills: [Skill]) -> [Gear] {
        catalog + skills.map { skill in
            Gear(id: "cape-" + skill.id.uuidString, name: skill.name + " Cape", slot: .cape, rarity: .mythic,
                 color: skill.color, description: "Earned by reaching level 99 in " + skill.name + ".",
                 price: nil, unlock: .skill(skill.id))
        }
    }
}

enum CharacterClass: String, Codable, CaseIterable, Identifiable {
    case adventurer, warrior, ranger, mage, scholar
    var id: Self { self }
    var color: String {
        switch self {
        case .adventurer: "green"
        case .warrior: "red"
        case .ranger: "brown"
        case .mage: "purple"
        case .scholar: "blue"
        }
    }
}

struct Appearance: Codable, Equatable {
    var skin = "honey"
    var hair = "brown"
    var hairstyle = "Short"
    var clothes = "green"
    var role: CharacterClass = .adventurer
    var beard: String?
}

struct Purchase: Codable, Equatable, Identifiable {
    var id: UUID
    var itemID: String
    var price: Int
    var date: Date
}

enum BossLook: String, Codable, CaseIterable, Identifiable {
    case guardian, wisp, golem
    var id: Self { self }
}

struct Boss: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var look = BossLook.guardian
    var started = Date.now
    var goal: UUID?
    var deadline: QuestDay?
    var maximum = 100
    var questDamage = 10
    var studyDamage = 1
    var linkedQuests: Set<UUID> = []
    var prize = Reward(xp: 250, gold: 100)
}

struct BossProgress {
    var damage: Int
    var goalCompleted: Bool
    var won: Bool
}

enum AchievementMetric: String, Codable, CaseIterable, Identifiable {
    case quests, focusMinutes, sessions, streak, skillLevel, allSkills, boss, yearly, revival, realRewards, regions, petStage, comfort, prestige
    var id: Self { self }
    var title: String {
        switch self {
        case .quests: "Completed tasks"
        case .focusMinutes: "Focused minutes"
        case .sessions: "Study sessions"
        case .streak: "Best streak"
        case .skillLevel: "Highest skill level"
        case .allSkills: "Lowest active skill level"
        case .boss: "Boss victories"
        case .yearly: "All yearly goals complete"
        case .revival: "Recoveries from zero HP"
        case .realRewards: "Real-life rewards claimed"
        case .regions: "World regions reached"
        case .petStage: "Highest pet stage"
        case .comfort: "Home comfort"
        case .prestige: "Prestige rank"
        }
    }
}

struct AchievementRule: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var icon: String
    var metric: AchievementMetric
    var target: Int
    var hidden = false
    var reward = Reward(xp: 0, gold: 0)

    static let builtIn: [Self] = [
        .init(id: "first", name: "First Steps", icon: "shoeprints.fill", metric: .quests, target: 1, reward: .init(xp: 25, gold: 10)),
        .init(id: "focus", name: "Focused Mind", icon: "hourglass", metric: .sessions, target: 1),
        .init(id: "scholar", name: "Scholar", icon: "book", metric: .focusMinutes, target: 600),
        .init(id: "dedicated", name: "Dedicated Scholar", icon: "books.vertical", metric: .focusMinutes, target: 6_000),
        .init(id: "academic", name: "Academic Master", icon: "graduationcap", metric: .focusMinutes, target: 60_000),
        .init(id: "week", name: "Seven-Day Streak", icon: "flame", metric: .streak, target: 7),
        .init(id: "month", name: "Thirty-Day Streak", icon: "flame.fill", metric: .streak, target: 30),
        .init(id: "hundred", name: "One Hundred Days", icon: "sun.max", metric: .streak, target: 100),
        .init(id: "year", name: "One Year of Consistency", icon: "calendar", metric: .streak, target: 365),
        .init(id: "grinder", name: "The Grinder", icon: "bolt", metric: .quests, target: 1_000),
        .init(id: "level10", name: "Apprentice", icon: "star", metric: .skillLevel, target: 10),
        .init(id: "level50", name: "Expert", icon: "star.leadinghalf.filled", metric: .skillLevel, target: 50),
        .init(id: "master", name: "Master of One", icon: "star.fill", metric: .skillLevel, target: 99),
        .init(id: "max", name: "Max Cape", icon: "sparkles", metric: .allSkills, target: 99, hidden: true),
        .init(id: "boss", name: "First Boss Defeated", icon: "shield", metric: .boss, target: 1),
        .init(id: "yearly", name: "New Year Champion", icon: "flag.checkered", metric: .yearly, target: 1),
        .init(id: "revival", name: "Comeback", icon: "heart", metric: .revival, target: 1),
        .init(id: "treat", name: "Earned It", icon: "gift", metric: .realRewards, target: 1),
        .init(id: "wayfarer", name: "Wayfarer", icon: "map", metric: .regions, target: 3),
        .init(id: "worldwalker", name: "World Walker", icon: "globe", metric: .regions, target: 6, hidden: true),
        .init(id: "evolution", name: "First Evolution", icon: "pawprint", metric: .petStage, target: 2),
        .init(id: "bestfriends", name: "Best Friends", icon: "pawprint.fill", metric: .petStage, target: 4),
        .init(id: "cozy", name: "Cozy Home", icon: "house", metric: .comfort, target: 30),
        .init(id: "freshstart", name: "Fresh Start", icon: "arrow.counterclockwise", metric: .prestige, target: 1),
        .init(id: "starlit", name: "Starlit", icon: "moon.stars", metric: .prestige, target: 5, hidden: true)
    ]
}

struct AchievementUnlock: Codable, Equatable {
    var date: Date
    var reward: Reward
}

enum GameError: LocalizedError {
    case locked, funds, unavailable, fullHealth, invalidBoss, invalidAchievement, classLevel
    var errorDescription: String? {
        switch self {
        case .locked: "This item is still locked."
        case .funds: "You don’t have enough available gold."
        case .unavailable: "This item is unavailable."
        case .fullHealth: "Enable character health and use this when health is below 100."
        case .invalidBoss: "Enter a name, select a long-term goal, and choose a valid deadline."
        case .invalidAchievement: "Enter a name and a target greater than zero."
        case .classLevel: "Character classes unlock at level 10."
        }
    }
}

struct Gameplay: Codable, Equatable {
    var appearance = Appearance()
    var inventory: [String: Int] = [:]
    var equipped: [GearSlot: String] = [:]
    var purchases: [Purchase] = []
    var bosses: [Boss] = []
    var customAchievements: [AchievementRule] = []
    var unlocked: [String: AchievementUnlock] = [:]
    var recoveries = 0
    var lastHealth: Int?
    var dungeonRuns: [DungeonRun]?
    var dungeonSettings: DungeonSettings?
    var realRewards: RealRewardShelf?
    var recordsSeen: [String: Int]?
    var world: WorldJourney?
    var companionLog: [CompanionChange]?
    var home: HomeState?
    var collectionLog: [String: Date]?
    var prestige: [PrestigeEntry]?
    var seasonSettings: SeasonSettings?

    var spent: Int { purchases.reduce(0) { $0 + $1.price } + (realRewards?.spent ?? 0) }
    var achievements: [AchievementRule] { AchievementRule.builtIn + customAchievements }

    mutating func buy(_ item: Gear, available: Int, id: UUID, now: Date = .now) throws {
        if purchases.contains(where: { $0.id == id }) { return }
        guard let price = item.price else { throw GameError.locked }
        if !item.slot.consumable && inventory[item.id, default: 0] > 0 { return }
        guard available >= price else { throw GameError.funds }
        purchases.append(Purchase(id: id, itemID: item.id, price: price, date: now))
        inventory[item.id, default: 0] += 1
    }

    mutating func equip(_ item: Gear, now: Date = .now) throws {
        guard item.slot.equippable, inventory[item.id, default: 0] > 0 else { throw GameError.locked }
        equipped[item.slot] = equipped[item.slot] == item.id ? nil : item.id
        if item.slot == .pet {
            companionLog = (companionLog ?? []) + [CompanionChange(petID: equipped[.pet], at: now)]
        }
    }

    mutating func consume(_ item: Gear) throws -> Int {
        guard item.slot.consumable, let count = inventory[item.id], count > 0 else { throw GameError.unavailable }
        inventory[item.id] = count == 1 ? nil : count - 1
        return item.healing
    }

    func progress(_ boss: Boss, quests: QuestBook, study: StudyBook) -> BossProgress {
        let completions = quests.records.filter {
            $0.status == .complete && ($0.completedAt ?? .distantPast) >= boss.started
        }
        let questCount = completions.filter { boss.linkedQuests.contains($0.questID) && $0.questID != boss.goal }.count
        let seconds = study.sessions.filter { $0.bossID == boss.id && $0.ended >= boss.started }
            .reduce(0) { $0 + $1.seconds }
        let damage = min(boss.maximum, questCount * boss.questDamage + (seconds / 60) * boss.studyDamage)
        let completed = completions.contains { $0.questID == boss.goal }
        return BossProgress(damage: damage, goalCompleted: completed, won: completed && damage >= boss.maximum)
    }

    mutating func saveBoss(_ input: Boss, quests: QuestBook) throws {
        var boss = input
        boss.name = boss.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !boss.name.isEmpty, quests.quests.contains(where: { $0.id == boss.goal && $0.period != .daily }),
              let deadline = boss.deadline, deadline >= QuestDay(boss.started) else { throw GameError.invalidBoss }
        if let goal = boss.goal { boss.linkedQuests.remove(goal) }
        if let index = bosses.firstIndex(where: { $0.id == boss.id }) { bosses[index] = boss }
        else { bosses.append(boss) }
    }
}
