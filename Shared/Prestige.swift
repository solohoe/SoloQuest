import Foundation

struct PrestigeEntry: Codable, Equatable, Identifiable {
    var id: UUID
    var date: Date
    /// Lifetime XP when this prestige began, which becomes the start of the next cycle.
    var xp: Int
    /// The cycle level reached before prestiging.
    var level: Int
}

enum PrestigeRules {
    static let requiredLevel = 30
    static let names = ["Bronze", "Silver", "Gold", "Platinum", "Starlit"]
    static let cosmetics: [Int: String] = [1: "laurel-bronze", 2: "laurel-silver", 3: "laurel-gold",
                                           4: "laurel-platinum", 5: "starlit-mantle"]

    static func name(_ rank: Int) -> String {
        guard rank > 0 else { return "None" }
        return rank <= names.count ? names[rank - 1] : "Starlit \(rank - names.count + 1)"
    }
}

enum PrestigeError: LocalizedError {
    case level, undo
    var errorDescription: String? {
        switch self {
        case .level: "Reach character level \(PrestigeRules.requiredLevel) in this cycle to prestige."
        case .undo: "Only today’s most recent prestige can be undone."
        }
    }
}

extension Profile {
    var prestigeEntries: [PrestigeEntry] { game.prestige ?? [] }
    var prestigeRank: Int { prestigeEntries.count }
    var cycleXP: Int { max(0, progression.xp - (prestigeEntries.last?.xp ?? 0)) }

    /// The level for the current prestige cycle, used for display and dungeon scaling.
    var characterLevel: Int { LevelCurve.level(for: cycleXP, scale: progression.settings.curveScale) }

    /// The level from all XP ever earned, used for unlocks so prestige never removes access.
    var lifetimeLevel: Int { LevelCurve.level(for: progression.xp, scale: progression.settings.curveScale) }

    var canPrestige: Bool { characterLevel >= PrestigeRules.requiredLevel }

    mutating func prestige(id: UUID, now: Date = .now) throws {
        var entries = prestigeEntries
        if entries.contains(where: { $0.id == id }) { return }
        guard canPrestige else { throw PrestigeError.level }
        entries.append(PrestigeEntry(id: id, date: now, xp: progression.xp, level: characterLevel))
        game.prestige = entries
        if let cosmetic = PrestigeRules.cosmetics[entries.count], game.inventory[cosmetic] == nil {
            game.inventory[cosmetic] = 1
        }
    }

    /// Undo is limited to the latest prestige on the same day. Cosmetics stay owned, like other keepsakes.
    mutating func undoPrestige(now: Date = .now, calendar: Calendar = QuestDay.calendar) throws {
        guard var entries = game.prestige, let last = entries.last,
              QuestDay(last.date, calendar: calendar) == QuestDay(now, calendar: calendar) else { throw PrestigeError.undo }
        entries.removeLast()
        game.prestige = entries.isEmpty ? nil : entries
    }
}
