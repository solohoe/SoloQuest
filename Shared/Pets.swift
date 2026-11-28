import Foundation

struct PetSpecies: Identifiable, Equatable {
    let id: String
    let stages: [String]
    let traits: [String]

    static let all: [PetSpecies] = [
        .init(id: "sprout", stages: ["Seedling Sprout", "Leafling", "Bloomkin", "Grove Warden"],
              traits: ["A tiny sprout that leans toward finished tasks.",
                       "Two bright leaves unfurl as your routine takes root.",
                       "A small bloom opens after steady weeks of work.",
                       "A calm guardian of the grove, grown from consistency."]),
        .init(id: "fox", stages: ["Pocket Kit", "Trail Fox", "Ember Fox", "Aurora Fox"],
              traits: ["A curious kit that naps in your pack.",
                       "Quick on the trail and eager for the next quest.",
                       "Its tail glows like embers after long focus sessions.",
                       "Light ripples through its fur like the northern sky."]),
        .init(id: "moth", stages: ["Glow Grub", "Lantern Moth", "Moonwing", "Starlight Monarch"],
              traits: ["A soft grub with a faint inner light.",
                       "Luminous wings that brighten quiet study.",
                       "Silver wings that shimmer under the moon.",
                       "A radiant monarch that lights the whole camp."])
    ]

    static func find(_ id: String?) -> PetSpecies? { all.first { $0.id == id } }
}

/// Growth rules are fixed so bond stays comparable across companions.
enum PetGrowth {
    static let thresholds = [0, 300, 1_200, 3_600]
    static let rewards = [Reward(xp: 0, gold: 0), Reward(xp: 100, gold: 30), Reward(xp: 250, gold: 80), Reward(xp: 600, gold: 200)]
    static let taskBond = 10
    static let focusBondPerMinute = 1
    static let dailyFocusCap = 60

    static func grantID(pet: String, stage: Int) -> String { "pet-\(pet)-stage-\(stage)" }
}

struct CompanionChange: Codable, Equatable {
    var petID: String?
    var at: Date
}

struct PetProgress: Equatable, Identifiable {
    var species: PetSpecies
    var bond: Int
    /// Stage numbers are 1 through 4, with the civil day each stage was reached.
    var reached: [Int: QuestDay]
    var id: String { species.id }

    var stage: Int { reached.keys.max() ?? 1 }
    var stageName: String { species.stages[stage - 1] }
    var nextThreshold: Int? { stage < PetGrowth.thresholds.count ? PetGrowth.thresholds[stage] : nil }
}

extension Profile {
    var activeCompanionID: String? { game.equipped[.pet] }

    /// Bond each pet earned while it was the active companion, by civil day.
    func petBondLog(calendar: Calendar = QuestDay.calendar) -> [String: [QuestDay: Int]] {
        let changes = (game.companionLog ?? []).sorted { $0.at < $1.at }
        guard !changes.isEmpty else { return [:] }
        func companion(at date: Date) -> String? { changes.last { $0.at <= date }?.petID }
        var log: [String: [QuestDay: Int]] = [:]
        for record in questBook.records where record.status == .complete {
            guard let completed = record.completedAt, let pet = companion(at: completed) else { continue }
            log[pet, default: [:]][QuestDay(completed, calendar: calendar), default: 0] += PetGrowth.taskBond
        }
        var focus: [String: [QuestDay: Int]] = [:]
        for session in study.sessions where !session.manual {
            guard let pet = companion(at: session.ended) else { continue }
            focus[pet, default: [:]][session.day, default: 0] += session.seconds
        }
        for (pet, days) in focus {
            for (day, seconds) in days {
                log[pet, default: [:]][day, default: 0] += min(PetGrowth.dailyFocusCap, seconds / 60) * PetGrowth.focusBondPerMinute
            }
        }
        return log
    }

    func petProgress(calendar: Calendar = QuestDay.calendar) -> [PetProgress] {
        let log = petBondLog(calendar: calendar)
        return PetSpecies.all.filter { game.inventory[$0.id, default: 0] > 0 || log[$0.id] != nil }.map { species in
            var reached: [Int: QuestDay] = [:]
            if let first = (game.companionLog ?? []).first(where: { $0.petID == species.id }) {
                reached[1] = QuestDay(first.at, calendar: calendar)
            }
            var total = 0
            for (day, bond) in (log[species.id] ?? [:]).sorted(by: { $0.key < $1.key }) {
                total += bond
                for stage in 2...PetGrowth.thresholds.count where reached[stage] == nil && total >= PetGrowth.thresholds[stage - 1] {
                    reached[stage] = day
                }
            }
            return PetProgress(species: species, bond: total, reached: reached)
        }
    }

    var activePetStage: Int {
        guard let id = activeCompanionID else { return 1 }
        return petProgress().first { $0.id == id }?.stage ?? 1
    }

    mutating func reconcilePetRewards(now: Date = .now) {
        if game.companionLog == nil, let pet = activeCompanionID {
            game.companionLog = [CompanionChange(petID: pet, at: now)]
        }
        for pet in petProgress() {
            for (stage, day) in pet.reached where stage > 1 {
                let reward = PetGrowth.rewards[stage - 1]
                progression.putGameGrant(id: PetGrowth.grantID(pet: pet.id, stage: stage),
                                         title: pet.species.stages[stage - 1], reward: reward, day: day)
            }
        }
    }
}
