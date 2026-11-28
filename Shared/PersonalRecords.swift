import Foundation

enum PersonalRecordKind: String, Codable, CaseIterable, Identifiable {
    case tasksInDay, focusInDay, focusInWeek, longestSession, xpInDay, bestStreak, fastestWeeklyDungeon
    var id: Self { self }

    var title: String {
        switch self {
        case .tasksInDay: "Most tasks in a day"
        case .focusInDay: "Most focus in a day"
        case .focusInWeek: "Most focus in a week"
        case .longestSession: "Longest focus session"
        case .xpInDay: "Most XP in a day"
        case .bestStreak: "Best streak"
        case .fastestWeeklyDungeon: "Fastest weekly dungeon"
        }
    }

    var icon: String {
        switch self {
        case .tasksInDay: "checkmark.circle"
        case .focusInDay: "timer"
        case .focusInWeek: "calendar"
        case .longestSession: "hourglass"
        case .xpInDay: "star"
        case .bestStreak: "flame"
        case .fastestWeeklyDungeon: "shield"
        }
    }

    var lowerIsBetter: Bool { self == .fastestWeeklyDungeon }
    var weekly: Bool { self == .focusInWeek }

    func format(_ value: Int) -> String {
        switch self {
        case .tasksInDay: value == 1 ? "1 task" : "\(value.formatted()) tasks"
        case .focusInDay, .focusInWeek, .longestSession:
            value < 60 ? "\(value) min" : value % 60 == 0 ? "\(value / 60) h" : "\(value / 60) h \(value % 60) min"
        case .xpInDay: "\(value.formatted()) XP"
        case .bestStreak: value == 1 ? "1 day" : "\(value.formatted()) days"
        case .fastestWeeklyDungeon: value == 1 ? "1 day" : "\(value) days"
        }
    }
}

struct RecordImprovement: Equatable {
    var day: QuestDay
    var value: Int
}

struct PersonalRecord: Equatable, Identifiable {
    var kind: PersonalRecordKind
    var value: Int
    /// The day the record was set, or the first day of the week for weekly records. Streaks have no single day.
    var day: QuestDay?
    var improvements: [RecordImprovement]
    var id: PersonalRecordKind { kind }

    var previous: Int? { improvements.count > 1 ? improvements[improvements.count - 2].value : nil }

    func beats(_ seen: Int?) -> Bool {
        guard let seen else { return true }
        return kind.lowerIsBetter ? value < seen : value > seen
    }
}

extension Profile {
    /// Records derive from history, so reopening a task or correcting a session updates them immediately.
    func personalRecords(calendar: Calendar = QuestDay.calendar) -> [PersonalRecord] {
        var series: [PersonalRecordKind: [QuestDay: Int]] = [:]
        for record in questBook.records where record.status == .complete {
            guard let completed = record.completedAt else { continue }
            series[.tasksInDay, default: [:]][QuestDay(completed, calendar: calendar), default: 0] += 1
        }
        let timed = study.sessions.filter { !$0.manual }
        for session in timed {
            series[.focusInDay, default: [:]][session.day, default: 0] += session.seconds
            series[.focusInWeek, default: [:]][Self.weekStart(session.day, calendar: calendar), default: 0] += session.seconds
            let longest = max(series[.longestSession]?[session.day] ?? 0, session.seconds)
            series[.longestSession, default: [:]][session.day] = longest
        }
        for kind in [PersonalRecordKind.focusInDay, .focusInWeek, .longestSession] {
            series[kind] = series[kind]?.mapValues { $0 / 60 }
        }
        for grant in progression.ledger where grant.active && grant.reward.xp > 0 {
            series[.xpInDay, default: [:]][grant.day, default: 0] += grant.reward.xp
        }
        for run in game.dungeonRuns ?? [] where run.cadence == .weekly {
            guard let won = dungeonProgress(run).victoryDate,
                  let days = run.enteredOn.distance(to: won, calendar: calendar) else { continue }
            let fastest = min(series[.fastestWeeklyDungeon]?[won] ?? (days + 1), days + 1)
            series[.fastestWeeklyDungeon, default: [:]][won] = fastest
        }

        var records: [PersonalRecord] = []
        for kind in PersonalRecordKind.allCases {
            if kind == .bestStreak {
                let streak = progression.bestStreak
                if streak > 0 { records.append(PersonalRecord(kind: kind, value: streak, day: nil, improvements: [])) }
                continue
            }
            var improvements: [RecordImprovement] = []
            for (day, value) in (series[kind] ?? [:]).sorted(by: { $0.key < $1.key }) where value > 0 {
                guard let best = improvements.last?.value else {
                    improvements.append(RecordImprovement(day: day, value: value))
                    continue
                }
                if kind.lowerIsBetter ? value < best : value > best {
                    improvements.append(RecordImprovement(day: day, value: value))
                }
            }
            if let best = improvements.last {
                records.append(PersonalRecord(kind: kind, value: best.value, day: best.day, improvements: improvements))
            }
        }
        return records
    }

    static func weekStart(_ day: QuestDay, calendar: Calendar = QuestDay.calendar) -> QuestDay {
        var week = calendar
        week.firstWeekday = 2
        guard let date = day.date(in: calendar), let start = week.dateInterval(of: .weekOfYear, for: date)?.start else {
            return day
        }
        return QuestDay(start, calendar: calendar)
    }

    /// Records not yet acknowledged on the Records screen.
    func newPersonalRecords(calendar: Calendar = QuestDay.calendar) -> [PersonalRecord] {
        let seen = game.recordsSeen ?? [:]
        return personalRecords(calendar: calendar).filter { $0.beats(seen[$0.kind.rawValue]) }
    }

    /// Records whose current best was set on the given day, or during its week for weekly records.
    func personalRecords(setOn day: QuestDay, calendar: Calendar = QuestDay.calendar) -> [PersonalRecord] {
        personalRecords(calendar: calendar).filter { record in
            guard let set = record.day else { return false }
            return record.kind.weekly ? set == Self.weekStart(day, calendar: calendar) : set == day
        }
    }

    mutating func acknowledgePersonalRecords(calendar: Calendar = QuestDay.calendar) {
        var seen = game.recordsSeen ?? [:]
        for record in personalRecords(calendar: calendar) where record.beats(seen[record.kind.rawValue]) {
            seen[record.kind.rawValue] = record.value
        }
        game.recordsSeen = seen
    }
}
