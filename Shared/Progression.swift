import Foundation

struct Skill: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var icon = "sparkles"
    var color = "green"
    var archived = false
    var lifeProfileID: UUID?
    var roadmap: [LearningMilestone]?

    static let starters: [Skill] = [
        Skill(name: "Discipline", icon: "flame", color: "orange"),
        Skill(name: "Knowledge", icon: "book", color: "blue"),
        Skill(name: "Programming", icon: "chevron.left.forwardslash.chevron.right", color: "purple"),
        Skill(name: "Cybersecurity", icon: "lock.shield", color: "green"),
        Skill(name: "Strength", icon: "dumbbell", color: "orange"),
        Skill(name: "Endurance", icon: "figure.run", color: "green"),
        Skill(name: "Creativity", icon: "paintbrush", color: "purple"),
        Skill(name: "Wealth", icon: "dollarsign.circle", color: "blue")
    ]

    static let templates = ["Strength", "Endurance", "Vitality", "Knowledge", "Cybersecurity",
                            "Networking", "Cloud Computing", "Programming", "Discipline",
                            "Wealth", "Wisdom", "Creativity", "Cooking"]
}

enum LevelCurve {
    static func threshold(_ level: Int, scale: Int = 30) -> Int {
        let n = min(99, max(1, level)) - 1
        return scale * n * n + (4 * n * n * n + 2) / 5
    }

    static func level(for xp: Int, scale: Int = 30) -> Int {
        (1...99).last { threshold($0, scale: scale) <= xp } ?? 1
    }
}

struct Reward: Codable, Equatable {
    var xp: Int
    var gold: Int
}

struct RewardSettings: Codable, Equatable {
    static let defaultWeekly = Reward(xp: 150, gold: 30)

    var daily = Reward(xp: 50, gold: 10)
    /// Optional so profiles saved before weekly goals keep decoding.
    var weekly: Reward?
    var monthly = Reward(xp: 500, gold: 100)
    var yearly = Reward(xp: 2_500, gold: 500)
    var perfect = Reward(xp: 100, gold: 50)
    var seven = Reward(xp: 250, gold: 100)
    var thirty = Reward(xp: 1_000, gold: 500)
    var curveScale = 30
    var healthAdjustments = [20, 10, 0, -5, -10]

    func reward(for quest: Quest) -> Reward {
        let base: Reward
        switch quest.period {
        case .daily: base = daily
        case .weekly: base = weekly ?? RewardSettings.defaultWeekly
        case .monthly: base = monthly
        case .yearly: base = yearly
        }
        let halves: Int
        switch quest.difficulty {
        case .easy: halves = 1
        case .medium: halves = 2
        case .hard: halves = 4
        case .elite: halves = 8
        }
        return Reward(xp: (quest.customXP ?? (base.xp * halves + 1) / 2),
                      gold: (quest.customGold ?? (base.gold * halves + 1) / 2))
    }
}

struct RewardGrant: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var day: QuestDay
    var reward: Reward
    var skillXP: [UUID: Int] = [:]
    var active = true
    var health = 0

    static func split(_ xp: Int, weights: [UUID: Int]) -> [UUID: Int] {
        let sum = weights.values.reduce(0, +)
        guard sum > 0 else { return [:] }
        let shares = weights.map { (id: $0.key, scaled: xp * $0.value) }.sorted {
            let left = $0.scaled % sum
            let right = $1.scaled % sum
            return left == right ? $0.id.uuidString < $1.id.uuidString : left > right
        }
        let allocated = shares.reduce(0) { $0 + $1.scaled / sum }
        return Dictionary(uniqueKeysWithValues: shares.enumerated().map { index, share in
            (share.id, share.scaled / sum + (index < xp - allocated ? 1 : 0))
        })
    }
}

struct HealthEntry: Codable, Equatable {
    var day: QuestDay
    var delta: Int
}

struct Progression: Codable, Equatable {
    var skills: [Skill] = []
    var settings = RewardSettings()
    var ledger: [RewardGrant] = []
    var healthLog: [HealthEntry] = []
    var healthStart: QuestDay?
    var recoveryItems: [QuestDay: Int]?
    var restThrough: QuestDay?
    var currentStreak = 0
    var bestStreak = 0
    /// Set once the starter skills were offered, so deleting them never brings them back.
    var starterSkillsAdded: Bool?

    var xp: Int { ledger.reduce(0) { $0 + ($1.active ? $1.reward.xp : 0) } }
    var gold: Int { ledger.reduce(0) { $0 + ($1.active ? $1.reward.gold : 0) } }
    var health: Int {
        let rewards = Dictionary(grouping: ledger.filter { $0.active && $0.health > 0 }, by: \.day)
        let adjustments = Dictionary(uniqueKeysWithValues: healthLog.map { ($0.day, $0.delta) })
        let days = Set(rewards.keys).union(adjustments.keys).union((recoveryItems ?? [:]).keys).sorted()
        return days.reduce(100) { health, day in
            let healed = min(100, health + (recoveryItems?[day] ?? 0) + (rewards[day] ?? []).reduce(0) { $0 + $1.health })
            return min(100, max(0, healed + (adjustments[day] ?? 0)))
        }
    }

    func xp(for skill: UUID) -> Int {
        ledger.reduce(0) { $0 + ($1.active ? ($1.skillXP[skill] ?? 0) : 0) }
    }

    mutating func reconcile(_ book: QuestBook, study: StudyBook? = nil, now: Date = .now, calendar: Calendar = QuestDay.calendar) {
        let today = QuestDay(now, calendar: calendar)
        var indices = Dictionary(uniqueKeysWithValues: ledger.enumerated().map { ($0.element.id, $0.offset) })
        for index in ledger.indices { ledger[index].active = false }

        let quests = Dictionary(uniqueKeysWithValues: book.everyTask.map { ($0.id, $0) })
        for record in book.records where record.status == .complete {
            guard let quest = quests[record.questID], let completed = record.completedAt else { continue }
            let reward = settings.reward(for: quest)
            var grant = RewardGrant(id: "quest-" + record.id.uuidString, title: record.title,
                                    day: record.occurrence ?? QuestDay(completed, calendar: calendar),
                                    reward: reward, skillXP: RewardGrant.split(reward.xp, weights: quest.skillWeights ?? [:]))
            if let start = healthStart, grant.day >= start {
                grant.health = quest.healthReward ?? 0
            }
            activate(grant, indices: &indices)
        }

        for session in study?.sessions ?? [] {
            let reward = session.reward
            let grant = RewardGrant(id: "study-" + session.id.uuidString,
                                    title: session.label,
                                    day: session.day, reward: reward,
                                    skillXP: RewardGrant.split(reward.xp, weights: session.weights))
            if let index = indices[grant.id] {
                ledger[index] = grant
            } else {
                activate(grant, indices: &indices)
            }
        }

        let daily = book.everyTask.filter { $0.period == .daily }
        let byDay = Dictionary(grouping: book.records.compactMap { record -> (QuestDay, QuestRecord)? in
            guard let occurrence = record.occurrence else { return nil }
            return (occurrence, record)
        }, by: { $0.0 })
        let first = daily.compactMap { $0.scheduleHistory.first?.effective }.min()
        var streak = 0
        var best = 0
        var settled = Set(healthLog.map(\.day))
        if let first, var date = first.date(in: calendar) {
            while QuestDay(date, calendar: calendar) <= today {
                let day = QuestDay(date, calendar: calendar)
                let states = Dictionary(uniqueKeysWithValues: (byDay[day] ?? []).map {
                    ($0.1.questID, $0.1.status)
                })
                let eligible = daily.filter { $0.wasPlanned(on: day, calendar: calendar) && states[$0.id] != .excused }
                let complete = eligible.filter { states[$0.id] == .complete }.count
                if !eligible.isEmpty {
                    if complete == eligible.count {
                        streak += 1
                        best = max(best, streak)
                        addBonus("perfect", title: "Perfect day", day: day, reward: settings.perfect, indices: &indices)
                        if streak == 7 {
                            addBonus("seven", title: "Seven-day streak", day: day, reward: settings.seven, indices: &indices)
                        }
                        if streak == 30 {
                            addBonus("thirty", title: "Thirty-day streak", day: day, reward: settings.thirty, indices: &indices)
                        }
                    } else if day < today {
                        streak = 0
                    }
                }

                if let started = healthStart, day >= started, day < today, !settled.contains(day) {
                    let resting = restThrough.map { day <= $0 } ?? false
                    let percent = eligible.isEmpty ? 0 : complete * 100 / eligible.count
                    let tier = percent == 100 ? 0 : percent >= 75 ? 1 : percent >= 50 ? 2 : percent >= 25 ? 3 : 4
                    let delta = resting || eligible.isEmpty ? 0 : settings.healthAdjustments[tier]
                    healthLog.append(HealthEntry(day: day, delta: delta))
                    settled.insert(day)
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: date), next > date else { break }
                date = next
            }
        }
        currentStreak = streak
        bestStreak = best
    }

    /// Adds the starter skills to a profile that has none. Runs once per profile.
    mutating func addStarterSkills() {
        guard starterSkillsAdded != true else { return }
        if skills.isEmpty { skills = Skill.starters.map { starter in
            var skill = starter
            skill.id = UUID()
            return skill
        } }
        starterSkillsAdded = true
    }

    mutating func saveSkill(_ skill: Skill) throws {
        var skill = skill
        skill.name = skill.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !skill.name.isEmpty else { throw ProgressionError.name }
        if let index = skills.firstIndex(where: { $0.id == skill.id }) {
            skills[index] = skill
        } else {
            skills.append(skill)
        }
    }

    private mutating func addBonus(_ type: String, title: String, day: QuestDay, reward: Reward,
                                   indices: inout [String: Int]) {
        activate(RewardGrant(id: "\(type)-\(day.year)-\(day.month)-\(day.day)",
                             title: title, day: day, reward: reward), indices: &indices)
    }

    private mutating func activate(_ grant: RewardGrant, indices: inout [String: Int]) {
        if let index = indices[grant.id] {
            ledger[index].active = true
            if grant.id.hasPrefix("quest-") { ledger[index].day = grant.day }
        } else {
            indices[grant.id] = ledger.count
            ledger.append(grant)
        }
    }
}

enum ProgressionError: LocalizedError {
    case name, weights
    var errorDescription: String? {
        switch self {
        case .name: "Enter a skill name."
        case .weights: "Skill percentages must add up to 100%."
        }
    }
}
