import Foundation

enum DungeonCadence: String, Codable, CaseIterable, Identifiable {
    case daily, weekly
    var id: Self { self }
    var title: String { self == .daily ? "Daily dungeon" : "Weekly dungeon" }

    func dates(on now: Date, calendar: Calendar = QuestDay.calendar) -> (first: QuestDay, last: QuestDay) {
        let today = QuestDay(now, calendar: calendar)
        guard self == .weekly else { return (today, today) }
        var week = calendar
        week.firstWeekday = 2
        let start = week.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let end = week.date(byAdding: .day, value: 6, to: start) ?? now
        return (QuestDay(start, calendar: calendar), QuestDay(end, calendar: calendar))
    }
}

struct DungeonSettings: Codable, Equatable {
    var questDamage = 100
    var focusDamagePerMinute = 3
    var dailyFocusCap = 60
    var perfectDayDamage = 100
}

struct DungeonSlot: Codable, Hashable {
    let taskID: UUID
    let day: QuestDay
}

struct DungeonRun: Codable, Equatable, Identifiable {
    let id: String
    let cadence: DungeonCadence
    let enteredOn: QuestDay
    let end: QuestDay
    let slots: Set<DungeonSlot>
    let rules: DungeonSettings
    let floorHealth: [Int]
    let reward: Reward

    static func key(_ cadence: DungeonCadence, first: QuestDay) -> String {
        "dungeon-" + cadence.rawValue + "-" + first.widgetKey
    }
}

struct DungeonProgress {
    var damage: Int
    var maxHealth: Int
    var cleared: Int
    var victoryDate: QuestDay?
    var won: Bool { victoryDate != nil }
}

extension Profile {
    func currentDungeon(_ cadence: DungeonCadence, now: Date = .now) -> DungeonRun? {
        let id = DungeonRun.key(cadence, first: cadence.dates(on: now).first)
        return game.dungeonRuns?.first { $0.id == id }
    }

    mutating func enterDungeon(_ cadence: DungeonCadence, now: Date = .now,
                               calendar: Calendar = QuestDay.calendar) {
        let today = QuestDay(now, calendar: calendar)
        let dates = cadence.dates(on: now, calendar: calendar)
        let id = DungeonRun.key(cadence, first: dates.first)
        var runs = game.dungeonRuns ?? []
        guard !runs.contains(where: { $0.id == id }) else { return }
        let rules = game.dungeonSettings ?? DungeonSettings()
        let remaining = max(0, today.distance(to: dates.last, calendar: calendar) ?? 0)
        let slots = (0...remaining).flatMap { offset -> [DungeonSlot] in
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return [] }
            let day = QuestDay(date, calendar: calendar)
            return questBook.quests.filter { $0.period == .daily && $0.isScheduled(on: day, calendar: calendar) }
                .map { DungeonSlot(taskID: $0.id, day: day) }
        }
        let count = cadence == .daily ? 3 : 5
        let level = LevelCurve.level(for: progression.xp, scale: progression.settings.curveScale)
        let estimated = slots.count * rules.questDamage
        let focusBudget = rules.focusDamagePerMinute * min(30, rules.dailyFocusCap) * (remaining + 1)
        let raw = max(count * 10, max(estimated, focusBudget) * (55 + level / 4) / 100)
        let floorHealth = (1...count).map { max(10, raw * $0 / (count * (count + 1) / 2)) }
        let reward = cadence == .daily ? Reward(xp: 75, gold: 35) : Reward(xp: 300, gold: 140)
        runs.append(DungeonRun(id: id, cadence: cadence, enteredOn: today, end: dates.last,
                               slots: Set(slots), rules: rules, floorHealth: floorHealth, reward: reward))
        game.dungeonRuns = runs
    }

    func dungeonProgress(_ run: DungeonRun) -> DungeonProgress {
        let maxHealth = run.floorHealth.reduce(0, +)
        let tasks = Dictionary(uniqueKeysWithValues: questBook.quests.map { ($0.id, $0) })
        let slots = Set(run.slots.compactMap { slot -> DungeonSlot? in
            guard let task = tasks[slot.taskID] else { return nil }
            let adjusted = task.creditDay(from: slot.day)
            guard adjusted >= run.enteredOn, adjusted <= run.end else { return nil }
            return DungeonSlot(taskID: slot.taskID, day: adjusted)
        })
        let days = Dictionary(grouping: slots, by: \.day)
        let relevant = questBook.records.compactMap { record -> (DungeonSlot, QuestStatus)? in
            guard let day = record.occurrence, day >= run.enteredOn, day <= run.end else { return nil }
            return (DungeonSlot(taskID: record.questID, day: day), record.status)
        }
        let status = Dictionary(uniqueKeysWithValues: relevant)
        var damageByDay: [QuestDay: Int] = [:]
        for (day, slots) in days {
            let eligible = slots.filter { status[$0] != .excused }
            let completed = eligible.filter { status[$0] == .complete }.count
            damageByDay[day, default: 0] += completed * run.rules.questDamage
            if completed > 0 && completed == eligible.count {
                damageByDay[day, default: 0] += run.rules.perfectDayDamage
            }
        }
        let sessions = study.sessions.filter { !$0.manual && $0.day >= run.enteredOn && $0.day <= run.end }
        for (day, records) in Dictionary(grouping: sessions, by: \.day) {
            let minutes = min(run.rules.dailyFocusCap, records.reduce(0) { $0 + $1.seconds } / 60)
            damageByDay[day, default: 0] += minutes * run.rules.focusDamagePerMinute
        }
        var damage = 0
        var victoryDate: QuestDay?
        for day in damageByDay.keys.sorted() {
            damage = min(maxHealth, damage + (damageByDay[day] ?? 0))
            if damage == maxHealth {
                victoryDate = day
                break
            }
        }
        var balance = damage
        var cleared = 0
        for floor in run.floorHealth {
            guard balance >= floor else { break }
            balance -= floor
            cleared += 1
        }
        return DungeonProgress(damage: damage, maxHealth: maxHealth, cleared: cleared, victoryDate: victoryDate)
    }

    mutating func reconcileDungeonRewards() {
        for run in game.dungeonRuns ?? [] {
            guard let date = dungeonProgress(run).victoryDate else { continue }
            progression.putGameGrant(id: run.id, title: run.cadence.title, reward: run.reward, day: date)
            if game.inventory["dungeon-charm"] == nil { game.inventory["dungeon-charm"] = 1 }
        }
    }
}
