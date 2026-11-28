import Foundation

enum Season: String, CaseIterable, Identifiable {
    case spring, summer, autumn, winter
    var id: Self { self }
    var title: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .spring: "camera.macro"
        case .summer: "sun.max"
        case .autumn: "leaf"
        case .winter: "snowflake"
        }
    }

    /// Cosmetics sold while the season is active, as gear IDs and gold prices.
    var shop: [(gear: String, price: Int)] {
        switch self {
        case .spring: [("blossom-crown", 80), ("petal-cape", 150), ("spring-meadow", 200)]
        case .summer: [("sun-hat", 80), ("tide-cape", 150), ("summer-shore", 200)]
        case .autumn: [("harvest-crown", 80), ("maple-cape", 150), ("autumn-grove", 200)]
        case .winter: [("frost-hood", 80), ("aurora-cape", 150), ("winter-night", 200)]
        }
    }

    var keepsake: String {
        switch self {
        case .spring: "seedling-charm"
        case .summer: "sea-glass"
        case .autumn: "golden-leaf"
        case .winter: "snow-globe"
        }
    }

    /// The first month of the season in the northern hemisphere.
    var northernStart: Int {
        switch self {
        case .spring: 3
        case .summer: 6
        case .autumn: 9
        case .winter: 12
        }
    }

    static func owning(_ gearID: String) -> Season? {
        allCases.first { $0.keepsake == gearID || $0.shop.contains { $0.gear == gearID } }
    }
}

struct SeasonSettings: Codable, Equatable {
    var enabled = true
    var southernHemisphere = false
}

enum SeasonChallenge {
    static let tasks = 40
    static let focusMinutes = 300
    static let reward = Reward(xp: 400, gold: 150)
}

struct SeasonWindow: Equatable, Hashable, Identifiable {
    var season: Season
    var first: QuestDay
    var last: QuestDay
    var southern: Bool

    var id: String { "season-\(southern ? "s" : "n")-\(season.rawValue)-\(first.year)" }
    func contains(_ day: QuestDay) -> Bool { day >= first && day <= last }

    static func containing(_ day: QuestDay, southern: Bool, calendar: Calendar = QuestDay.calendar) -> SeasonWindow {
        let shifted = southern ? (day.month + 5) % 12 + 1 : day.month
        let season: Season
        switch shifted {
        case 3...5: season = .spring
        case 6...8: season = .summer
        case 9...11: season = .autumn
        default: season = .winter
        }
        let startMonth = southern ? (season.northernStart + 5) % 12 + 1 : season.northernStart
        let startYear = day.month >= startMonth ? day.year : day.year - 1
        let start = calendar.date(from: DateComponents(year: startYear, month: startMonth, day: 1)) ?? .now
        let end = calendar.date(byAdding: DateComponents(month: 3, day: -1), to: start) ?? start
        return SeasonWindow(season: season, first: QuestDay(start, calendar: calendar),
                            last: QuestDay(end, calendar: calendar), southern: southern)
    }
}

struct SeasonProgress: Equatable {
    var window: SeasonWindow
    var tasks: Int
    var focusMinutes: Int
    var completedOn: QuestDay?
    var complete: Bool { completedOn != nil }
}

enum SeasonError: LocalizedError {
    case outOfSeason, owned, funds, disabled
    var errorDescription: String? {
        switch self {
        case .outOfSeason: "This item returns when its season comes back."
        case .owned: "You already own this item."
        case .funds: "You don’t have enough available gold."
        case .disabled: "Turn on the seasonal catalog to shop for seasonal items."
        }
    }
}

extension Profile {
    var seasonSettings: SeasonSettings { game.seasonSettings ?? SeasonSettings() }

    func currentSeason(now: Date = .now, calendar: Calendar = QuestDay.calendar) -> SeasonWindow {
        SeasonWindow.containing(QuestDay(now, calendar: calendar), southern: seasonSettings.southernHemisphere, calendar: calendar)
    }

    func seasonProgress(_ window: SeasonWindow, calendar: Calendar = QuestDay.calendar) -> SeasonProgress {
        var daily: [QuestDay: (tasks: Int, seconds: Int)] = [:]
        for record in questBook.records where record.status == .complete {
            guard let completed = record.completedAt else { continue }
            let day = QuestDay(completed, calendar: calendar)
            if window.contains(day) { daily[day, default: (0, 0)].tasks += 1 }
        }
        for session in study.sessions where !session.manual && window.contains(session.day) {
            daily[session.day, default: (0, 0)].seconds += session.seconds
        }
        var tasks = 0
        var seconds = 0
        var completedOn: QuestDay?
        for (day, totals) in daily.sorted(by: { $0.key < $1.key }) {
            tasks += totals.tasks
            seconds += totals.seconds
            if completedOn == nil && tasks >= SeasonChallenge.tasks && seconds / 60 >= SeasonChallenge.focusMinutes {
                completedOn = day
            }
        }
        return SeasonProgress(window: window, tasks: tasks, focusMinutes: seconds / 60, completedOn: completedOn)
    }

    /// Every season window that holds recorded work, so past challenges reconcile after edits.
    func seasonWindowsWithActivity(calendar: Calendar = QuestDay.calendar) -> Set<SeasonWindow> {
        let southern = seasonSettings.southernHemisphere
        var days = Set(questBook.records.compactMap { $0.status == .complete ? $0.completedAt.map { QuestDay($0, calendar: calendar) } : nil })
        days.formUnion(study.sessions.filter { !$0.manual }.map(\.day))
        return Set(days.map { SeasonWindow.containing($0, southern: southern, calendar: calendar) })
    }

    mutating func reconcileSeasonalRewards() {
        for window in seasonWindowsWithActivity() {
            guard let day = seasonProgress(window).completedOn else { continue }
            progression.putGameGrant(id: window.id, title: "\(window.season.title) challenge \(window.first.year)",
                                     reward: SeasonChallenge.reward, day: day)
            if game.inventory[window.season.keepsake] == nil { game.inventory[window.season.keepsake] = 1 }
        }
    }

    mutating func buySeasonal(_ gearID: String, receipt: UUID, now: Date = .now) throws {
        if game.purchases.contains(where: { $0.id == receipt }) { return }
        guard seasonSettings.enabled else { throw SeasonError.disabled }
        guard let item = currentSeason(now: now).season.shop.first(where: { $0.gear == gearID }) else {
            throw SeasonError.outOfSeason
        }
        guard game.inventory[gearID, default: 0] == 0 else { throw SeasonError.owned }
        guard availableGold >= item.price else { throw SeasonError.funds }
        game.purchases.append(Purchase(id: receipt, itemID: gearID, price: item.price, date: now))
        game.inventory[gearID] = 1
    }
}
