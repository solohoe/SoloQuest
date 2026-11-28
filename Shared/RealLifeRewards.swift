import Foundation

enum RealRewardRequirement: String, Codable, CaseIterable, Identifiable {
    case none, level, streak, completedTasks, focusMinutes, dungeonVictories, goal
    var id: Self { self }

    var title: String {
        switch self {
        case .none: "No requirement"
        case .level: "Character level"
        case .streak: "Current streak"
        case .completedTasks: "Completed tasks"
        case .focusMinutes: "Timed focus minutes"
        case .dungeonVictories: "Dungeon victories"
        case .goal: "Complete a quest"
        }
    }

    /// Counted requirements restart after each claim so repeatable rewards are earned again.
    var restartsAfterClaim: Bool {
        switch self {
        case .completedTasks, .focusMinutes, .dungeonVictories, .goal: true
        case .none, .level, .streak: false
        }
    }
}

enum RealRewardCooldown: String, Codable, CaseIterable, Identifiable {
    case none, daily, weekly
    var id: Self { self }
    var title: String {
        switch self {
        case .none: "No cooldown"
        case .daily: "Once per day"
        case .weekly: "Once per week"
        }
    }
}

struct RealReward: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var detail = ""
    var icon = "gift"
    var cost = 100
    var requirement = RealRewardRequirement.none
    var target = 1
    var goalID: UUID?
    var cooldown = RealRewardCooldown.none
    var repeatable = true
    var archived = false
    var lifeProfileID: UUID?
    var created = Date.now

    static let icons = ["gift", "cup.and.saucer", "film", "gamecontroller", "book", "fork.knife",
                        "bag", "airplane", "music.note", "bed.double", "figure.walk", "sparkles"]

    static let suggestions: [RealReward] = [
        .init(title: "Watch an episode", icon: "film", cost: 60, cooldown: .daily),
        .init(title: "Coffee out", icon: "cup.and.saucer", cost: 120, requirement: .completedTasks, target: 5),
        .init(title: "Gaming hour", icon: "gamecontroller", cost: 150, requirement: .focusMinutes, target: 120),
        .init(title: "Movie night", icon: "film", cost: 300, cooldown: .weekly),
        .init(title: "New book", icon: "book", cost: 600, requirement: .streak, target: 7, cooldown: .weekly),
        .init(title: "Favorite dinner", icon: "fork.knife", cost: 400, requirement: .dungeonVictories, target: 3)
    ]
}

struct RealRewardRedemption: Codable, Equatable, Identifiable {
    var id: UUID
    var rewardID: UUID
    var title: String
    var cost: Int
    var date: Date
    var day: QuestDay
    var refunded: Date?
    var active: Bool { refunded == nil }
}

struct RealRewardShelf: Codable, Equatable {
    var rewards: [RealReward] = []
    var redemptions: [RealRewardRedemption] = []

    var spent: Int { redemptions.reduce(0) { $0 + ($1.active ? $1.cost : 0) } }

    func lastClaim(of id: UUID) -> RealRewardRedemption? {
        redemptions.filter { $0.rewardID == id && $0.active }.max { $0.date < $1.date }
    }
}

enum RealRewardState: Equatable {
    case ready
    case locked(progress: Int, target: Int)
    case cooling(until: QuestDay)
    case claimed
    case archived

    var inProgress: Bool {
        switch self {
        case .locked, .cooling: true
        case .ready, .claimed, .archived: false
        }
    }
}

enum RealRewardError: LocalizedError {
    case title, cost, target, goal, unavailable, funds, missing
    var errorDescription: String? {
        switch self {
        case .title: "Enter a reward name up to 80 characters."
        case .cost: "Choose a price between 0 and 100,000 gold."
        case .target: "Choose a requirement target between 1 and 1,000,000."
        case .goal: "Select the quest that earns this reward."
        case .unavailable: "This reward isn’t ready to claim yet."
        case .funds: "You don’t have enough available gold."
        case .missing: "This reward no longer exists."
        }
    }
}

extension Profile {
    var realRewards: RealRewardShelf { game.realRewards ?? RealRewardShelf() }

    /// The moment counted requirements start from: the reward's creation or its latest active claim.
    func realRewardBaseline(_ reward: RealReward) -> Date {
        max(reward.created, realRewards.lastClaim(of: reward.id)?.date ?? .distantPast)
    }

    func realRewardProgress(_ reward: RealReward, now: Date = .now) -> Int {
        let since = reward.requirement.restartsAfterClaim ? realRewardBaseline(reward) : .distantPast
        switch reward.requirement {
        case .none:
            return reward.target
        case .level:
            return LevelCurve.level(for: progression.xp, scale: progression.settings.curveScale)
        case .streak:
            return progression.currentStreak
        case .completedTasks:
            return questBook.records.filter { $0.status == .complete && ($0.completedAt ?? .distantPast) > since }.count
        case .goal:
            return questBook.records.contains {
                $0.questID == reward.goalID && $0.status == .complete && ($0.completedAt ?? .distantPast) > since
            } ? 1 : 0
        case .focusMinutes:
            return study.sessions.filter { !$0.manual && $0.ended > since }.reduce(0) { $0 + $1.seconds } / 60
        case .dungeonVictories:
            let claimed = realRewards.lastClaim(of: reward.id)?.day
            let created = QuestDay(reward.created)
            return (game.dungeonRuns ?? []).filter { run in
                guard let won = dungeonProgress(run).victoryDate else { return false }
                return claimed.map { won > $0 } ?? (won >= created)
            }.count
        }
    }

    func realRewardState(_ reward: RealReward, now: Date = .now, calendar: Calendar = QuestDay.calendar) -> RealRewardState {
        if reward.archived { return .archived }
        let last = realRewards.lastClaim(of: reward.id)
        if !reward.repeatable && last != nil { return .claimed }
        if let last, let until = Self.cooldownEnd(reward.cooldown, after: last.date, calendar: calendar),
           QuestDay(now, calendar: calendar) < until {
            return .cooling(until: until)
        }
        let target = reward.requirement == .none ? 0 : (reward.requirement == .goal ? 1 : reward.target)
        let progress = realRewardProgress(reward, now: now)
        return progress >= target ? .ready : .locked(progress: progress, target: target)
    }

    static func cooldownEnd(_ cooldown: RealRewardCooldown, after date: Date,
                            calendar: Calendar = QuestDay.calendar) -> QuestDay? {
        switch cooldown {
        case .none:
            return nil
        case .daily:
            return calendar.date(byAdding: .day, value: 1, to: date).map { QuestDay($0, calendar: calendar) }
        case .weekly:
            var week = calendar
            week.firstWeekday = 2
            guard let start = week.dateInterval(of: .weekOfYear, for: date)?.start,
                  let next = week.date(byAdding: .day, value: 7, to: start) else { return nil }
            return QuestDay(next, calendar: calendar)
        }
    }

    func realRewardInScope(_ reward: RealReward) -> Bool {
        reward.lifeProfileID == nil || questBook.matchesLifeProfile(reward.lifeProfileID)
    }

    var readyRealRewards: [RealReward] {
        realRewards.rewards.filter {
            realRewardInScope($0) && availableGold >= $0.cost && realRewardState($0) == .ready
        }
    }

    mutating func saveRealReward(_ input: RealReward) throws {
        var reward = input
        reward.title = reward.title.trimmingCharacters(in: .whitespacesAndNewlines)
        reward.detail = String(reward.detail.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard !reward.title.isEmpty, reward.title.count <= 80 else { throw RealRewardError.title }
        guard (0...100_000).contains(reward.cost) else { throw RealRewardError.cost }
        switch reward.requirement {
        case .none:
            reward.target = 1
            reward.goalID = nil
        case .goal:
            reward.target = 1
            guard let goal = reward.goalID, questBook.quests.contains(where: { $0.id == goal }) else {
                throw RealRewardError.goal
            }
        default:
            reward.goalID = nil
            guard (1...1_000_000).contains(reward.target) else { throw RealRewardError.target }
        }
        if let scope = reward.lifeProfileID, !questBook.lifeWorkspace.profiles.contains(where: { $0.id == scope }) {
            reward.lifeProfileID = nil
        }
        var shelf = realRewards
        if let index = shelf.rewards.firstIndex(where: { $0.id == reward.id }) {
            reward.created = shelf.rewards[index].created
            shelf.rewards[index] = reward
        } else {
            shelf.rewards.append(reward)
        }
        game.realRewards = shelf
    }

    /// Rewards with claim history are archived so receipts keep a valid reference.
    mutating func removeRealReward(_ id: UUID) {
        var shelf = realRewards
        guard let index = shelf.rewards.firstIndex(where: { $0.id == id }) else { return }
        if shelf.redemptions.contains(where: { $0.rewardID == id }) {
            shelf.rewards[index].archived = true
        } else {
            shelf.rewards.remove(at: index)
        }
        game.realRewards = shelf
    }

    mutating func setRealReward(_ id: UUID, archived: Bool) {
        var shelf = realRewards
        guard let index = shelf.rewards.firstIndex(where: { $0.id == id }) else { return }
        shelf.rewards[index].archived = archived
        game.realRewards = shelf
    }

    /// Claims are keyed by a caller-provided ID, so a retried write records a single receipt.
    mutating func redeemRealReward(_ id: UUID, claim: UUID, now: Date = .now,
                                   calendar: Calendar = QuestDay.calendar) throws {
        var shelf = realRewards
        if shelf.redemptions.contains(where: { $0.id == claim }) { return }
        guard let reward = shelf.rewards.first(where: { $0.id == id }) else { throw RealRewardError.missing }
        guard realRewardState(reward, now: now, calendar: calendar) == .ready else { throw RealRewardError.unavailable }
        guard availableGold >= reward.cost else { throw RealRewardError.funds }
        shelf.redemptions.append(RealRewardRedemption(id: claim, rewardID: reward.id, title: reward.title,
                                                      cost: reward.cost, date: now, day: QuestDay(now, calendar: calendar)))
        game.realRewards = shelf
    }

    /// Undoing a claim returns its gold and keeps the receipt in history.
    mutating func refundRealReward(_ claim: UUID, now: Date = .now) {
        var shelf = realRewards
        guard let index = shelf.redemptions.firstIndex(where: { $0.id == claim }),
              shelf.redemptions[index].active else { return }
        shelf.redemptions[index].refunded = now
        game.realRewards = shelf
    }
}
