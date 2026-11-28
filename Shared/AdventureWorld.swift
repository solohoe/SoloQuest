import Foundation

enum RegionGate: Equatable {
    case none
    case dungeonVictories(Int)
    case skillLevel(Int)
    case streak(Int)

    var summary: String {
        switch self {
        case .none: "Open road"
        case .dungeonVictories(let count): count == 1 ? "Win a dungeon" : "Win \(count) dungeons"
        case .skillLevel(let level): "Reach level \(level) in any skill"
        case .streak(let days): "Reach a best streak of \(days) days"
        }
    }
}

struct WorldRegion: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let color: String
    let distance: Int
    let gate: RegionGate
    let reward: Reward
    let keepsake: String?
    let description: String

    var grantID: String { "region-" + id }

    static let catalog: [WorldRegion] = [
        .init(id: "meadow", name: "Willow Meadow", icon: "leaf", color: "green", distance: 0, gate: .none,
              reward: Reward(xp: 0, gold: 0), keepsake: nil,
              description: "Your camp sits at the edge of a quiet meadow. Every finished task is a step down the road."),
        .init(id: "market", name: "River Market", icon: "water.waves", color: "blue", distance: 150, gate: .none,
              reward: Reward(xp: 100, gold: 40), keepsake: "river-lantern",
              description: "Traders gather where the river bends. Lanterns float along the water at dusk."),
        .init(id: "forest", name: "Whispering Forest", icon: "tree", color: "green", distance: 400, gate: .none,
              reward: Reward(xp: 200, gold: 80), keepsake: "whisper-acorn",
              description: "Old trees murmur as you pass. Paths here reward patient, steady focus."),
        .init(id: "cliffs", name: "Amber Cliffs", icon: "mountain.2", color: "gold", distance: 800,
              gate: .dungeonVictories(1), reward: Reward(xp: 350, gold: 140), keepsake: "amber-shard",
              description: "Sunlit cliffs guarded by the first dungeon. Only proven adventurers climb them."),
        .init(id: "pass", name: "Mistpeak Pass", icon: "cloud.fog", color: "purple", distance: 1_400,
              gate: .skillLevel(10), reward: Reward(xp: 500, gold: 200), keepsake: "mist-feather",
              description: "A narrow pass above the clouds. Travelers need real skill to keep their footing."),
        .init(id: "vault", name: "Lantern Vault", icon: "building.columns", color: "night", distance: 2_200,
              gate: .dungeonVictories(3), reward: Reward(xp: 750, gold: 300), keepsake: "vault-skyline",
              description: "An ancient vault lit by a thousand lanterns. Its keepers respect repeated victories."),
        .init(id: "summit", name: "Starfall Summit", icon: "sparkles", color: "purple", distance: 3_200,
              gate: .streak(14), reward: Reward(xp: 1_200, gold: 500), keepsake: "starfall-sky",
              description: "The highest peak, where stars fall close enough to touch. Consistency carries you here.")
    ]
}

/// Travel rules are fixed so distance stays comparable across journeys.
enum TravelRules {
    static let taskSteps = 10
    static let focusStepsPerMinute = 1
    static let dailyFocusCap = 60
    static let perfectDaySteps = 20
}

struct WorldJourney: Codable, Equatable {
    var started: Date
}

struct RegionProgress: Equatable, Identifiable {
    var region: WorldRegion
    var reachedOn: QuestDay?
    var distanceMet: Bool
    var gateMet: Bool
    var id: String { region.id }
    var reached: Bool { reachedOn != nil }
}

struct WorldProgress: Equatable {
    var distance: Int
    var regions: [RegionProgress]
    var log: [QuestDay: Int]

    var current: RegionProgress? { regions.last { $0.reached } }
    var next: RegionProgress? { regions.first { !$0.reached } }
    var reachedCount: Int { regions.filter(\.reached).count }
}

extension Profile {
    /// Steps per civil day after the journey began, derived from completed records, timed sessions and perfect days.
    func travelLog(calendar: Calendar = QuestDay.calendar) -> [QuestDay: Int] {
        guard let journey = game.world else { return [:] }
        var log: [QuestDay: Int] = [:]
        for record in questBook.records where record.status == .complete {
            guard let completed = record.completedAt, completed >= journey.started else { continue }
            log[QuestDay(completed, calendar: calendar), default: 0] += TravelRules.taskSteps
        }
        var focus: [QuestDay: Int] = [:]
        for session in study.sessions where !session.manual && session.ended >= journey.started {
            focus[session.day, default: 0] += session.seconds
        }
        for (day, seconds) in focus {
            log[day, default: 0] += min(TravelRules.dailyFocusCap, seconds / 60) * TravelRules.focusStepsPerMinute
        }
        let first = QuestDay(journey.started, calendar: calendar)
        for grant in progression.ledger where grant.active && grant.id.hasPrefix("perfect-") && grant.day >= first {
            log[grant.day, default: 0] += TravelRules.perfectDaySteps
        }
        return log
    }

    func worldProgress(calendar: Calendar = QuestDay.calendar) -> WorldProgress {
        let log = travelLog(calendar: calendar)
        let distance = log.values.reduce(0, +)
        let start = game.world.map { QuestDay($0.started, calendar: calendar) }
        var crossed: [Int: QuestDay] = [:]
        var total = 0
        for (day, steps) in log.sorted(by: { $0.key < $1.key }) {
            total += steps
            for region in WorldRegion.catalog where crossed[region.distance] == nil && total >= region.distance {
                crossed[region.distance] = day
            }
        }
        let victories = (game.dungeonRuns ?? []).filter { dungeonProgress($0).won }.count
        let skillLevel = progression.skills.filter { !$0.archived }.map {
            LevelCurve.level(for: progression.xp(for: $0.id), scale: progression.settings.curveScale)
        }.max() ?? 0
        var open = start != nil
        let regions = WorldRegion.catalog.map { region -> RegionProgress in
            let gateMet: Bool
            switch region.gate {
            case .none: gateMet = true
            case .dungeonVictories(let count): gateMet = victories >= count
            case .skillLevel(let level): gateMet = skillLevel >= level
            case .streak(let days): gateMet = progression.bestStreak >= days
            }
            let distanceMet = start != nil && distance >= region.distance
            let day = region.distance == 0 ? start : crossed[region.distance]
            let reached = open && distanceMet && gateMet
            open = reached
            return RegionProgress(region: region, reachedOn: reached ? day : nil, distanceMet: distanceMet, gateMet: gateMet)
        }
        return WorldProgress(distance: distance, regions: regions, log: log)
    }

    mutating func beginJourney(now: Date = .now) {
        guard game.world == nil else { return }
        game.world = WorldJourney(started: now)
    }

    /// Arrival grants stay keyed by region, so reversal deactivates them and replay reactivates the same grant.
    mutating func reconcileWorldRewards() {
        guard game.world != nil else { return }
        for region in worldProgress().regions {
            guard let day = region.reachedOn, region.region.reward.xp > 0 || region.region.reward.gold > 0 else { continue }
            progression.putGameGrant(id: region.region.grantID, title: "Arrived at " + region.region.name,
                                     reward: region.region.reward, day: day)
            if let keepsake = region.region.keepsake, game.inventory[keepsake] == nil { game.inventory[keepsake] = 1 }
        }
    }
}
