import Foundation

enum ReviewPeriod: String, Codable, CaseIterable, Identifiable {
    case weekly, monthly, yearly
    var id: Self { self }
    var unit: Calendar.Component {
        switch self {
        case .weekly: .weekOfYear
        case .monthly: .month
        case .yearly: .year
        }
    }
}

struct ReviewDayMetric: Identifiable {
    let day: QuestDay
    var planned = 0
    var completed = 0
    var focusSeconds = 0
    var id: QuestDay { day }
}

struct ReviewBreakdown: Identifiable {
    let id: UUID?
    let name: String
    let seconds: Int
}

struct ReviewMissedGoal: Identifiable {
    let id: UUID
    let name: String
    let deadline: QuestDay
}

struct PeriodMetrics {
    let start: QuestDay
    let end: QuestDay
    var days: [ReviewDayMetric]
    var goalCompletions = 0
    var xp = 0
    var gold = 0
    var skillLevels = 0
    var studySeconds = 0
    var byProfile: [ReviewBreakdown] = []
    var byProject: [ReviewBreakdown] = []
    var bySkill: [ReviewBreakdown] = []
    var missed: [ReviewMissedGoal] = []

    var completed: Int { days.reduce(0) { $0 + $1.completed } }
    var planned: Int { days.reduce(0) { $0 + $1.planned } }
    var completion: Double? { planned > 0 ? Double(completed) / Double(planned) : nil }
    var focusSeconds: Int { days.reduce(0) { $0 + $1.focusSeconds } }
}

struct PeriodReview {
    let period: ReviewPeriod
    let current: PeriodMetrics
    let previous: PeriodMetrics
    let upcoming: [ReviewMissedGoal]

    var suggestions: [String] {
        var text: [String] = []
        if !current.missed.isEmpty { text.append("Review missed deadlines and adjust any remaining work.") }
        if let rate = current.completion, let priorRate = previous.completion,
           priorRate - rate >= 0.15 {
            text.append("Completion dipped. Check whether your recurring workload still fits.")
        }
        if !upcoming.isEmpty { text.append("Choose one next step for an upcoming deadline.") }
        return text
    }

    func csv() -> String {
        var rows = [["period", "range_start", "range_end", "daily_tasks_planned", "daily_tasks_completed",
                     "goals_completed", "focus_seconds", "study_seconds", "xp", "gold", "skill_levels"]]
        for (name, metrics) in [("selected", current), ("previous", previous)] {
            rows.append([name, metrics.start.widgetKey, metrics.end.widgetKey, String(metrics.planned),
                         String(metrics.completed), String(metrics.goalCompletions), String(metrics.focusSeconds),
                         String(metrics.studySeconds), String(metrics.xp), String(metrics.gold), String(metrics.skillLevels)])
        }
        rows.append([])
        rows.append(["date", "daily_tasks_planned", "daily_tasks_completed", "focus_seconds"])
        rows += current.days.map { [$0.day.widgetKey, String($0.planned), String($0.completed), String($0.focusSeconds)] }
        rows.append([])
        rows.append(["focus_group", "name", "seconds"])
        for (name, entries) in [("profile", current.byProfile), ("project", current.byProject), ("skill", current.bySkill)] {
            rows += entries.map { [name, $0.name, String($0.seconds)] }
        }
        return rows.map { $0.map(Self.csvCell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func csvCell(_ value: String) -> String {
        let leading = value.drop(while: \.isWhitespace).first
        let text = leading.map { "=+-@".contains($0) } == true || value.first == "\t" || value.first == "\r"
            ? "'" + value : value
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

extension Profile {
    func periodReview(_ period: ReviewPeriod, containing reference: Date, scope: UUID? = nil,
                      now: Date = .now, calendar: Calendar = QuestDay.calendar) -> PeriodReview? {
        let today = calendar.startOfDay(for: now)
        guard let span = calendar.dateInterval(of: period.unit, for: min(reference, today)),
              let priorDate = calendar.date(byAdding: .day, value: -1, to: span.start),
              let prior = calendar.dateInterval(of: period.unit, for: priorDate),
              let last = calendar.date(byAdding: .day, value: -1, to: span.end),
              let previousLast = calendar.date(byAdding: .day, value: -1, to: prior.end) else { return nil }

        let end = min(last, today)
        let offset = calendar.dateComponents([.day], from: span.start, to: end).day ?? 0
        let priorEnd = end < last ? min(previousLast, calendar.date(byAdding: .day, value: offset, to: prior.start) ?? previousLast)
            : previousLast
        let todayDay = QuestDay(today, calendar: calendar)
        let current = reviewMetrics(from: span.start, through: end, asOf: todayDay, scope: scope, calendar: calendar)
        let previous = reviewMetrics(from: prior.start, through: priorEnd, asOf: todayDay, scope: scope, calendar: calendar)
        let goalsSoon = questBook.quests.compactMap { quest -> ReviewMissedGoal? in
            guard (scope == nil || quest.lifeProfileID == scope), quest.period != .daily, !quest.paused,
                  let due = quest.deadline, let distance = todayDay.distance(to: due, calendar: calendar),
                  (0...14).contains(distance), questBook.record(for: quest, on: todayDay)?.status != .complete else {
                return nil
            }
            return ReviewMissedGoal(id: quest.id, name: quest.title, deadline: due)
        }
        let projectSoon = openProjectDeadlines(scope: scope).filter {
            todayDay.distance(to: $0.deadline, calendar: calendar).map { (0...14).contains($0) } == true
        }
        let upcoming = (goalsSoon + projectSoon).sorted { $0.deadline < $1.deadline }
        return PeriodReview(period: period, current: current, previous: previous, upcoming: upcoming)
    }

    private func reviewMetrics(from start: Date, through end: Date, asOf: QuestDay, scope: UUID?, calendar: Calendar) -> PeriodMetrics {
        let startDay = QuestDay(start, calendar: calendar)
        let endDay = QuestDay(end, calendar: calendar)
        let book = questBook
        let byID = Dictionary(uniqueKeysWithValues: book.quests.map { ($0.id, $0) })
        let scoped = book.quests.filter { scope == nil || $0.lifeProfileID == scope }
        let daily = scoped.filter { $0.period == .daily }
        let records = Dictionary(grouping: book.records.compactMap { record in
            record.occurrence.map { ($0, record) }
        }, by: { $0.0 })
        var data: [ReviewDayMetric] = []
        let span = max(0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)
        for offset in 0...span {
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let day = QuestDay(date, calendar: calendar)
            let states = Dictionary(uniqueKeysWithValues: (records[day] ?? []).map { ($0.1.questID, $0.1.status) })
            let eligible = daily.filter { $0.wasPlanned(on: day, calendar: calendar) && states[$0.id] != .excused }
            data.append(ReviewDayMetric(day: day, planned: eligible.count,
                                        completed: eligible.filter { states[$0.id] == .complete }.count))
        }
        var metrics = PeriodMetrics(start: startDay, end: endDay, days: data)
        let inRange: (QuestDay) -> Bool = { $0 >= startDay && $0 <= endDay }
        let sessions = study.sessions.filter { session in
            inRange(session.day) && (scope == nil || reviewSessionScope(session, quests: byID) == scope)
        }
        let seconds = Dictionary(grouping: sessions, by: \.day).mapValues { $0.reduce(0) { $0 + $1.seconds } }
        for index in metrics.days.indices { metrics.days[index].focusSeconds = seconds[metrics.days[index].day] ?? 0 }
        metrics.studySeconds = sessions.filter { $0.taskFocus == nil }.reduce(0) { $0 + $1.seconds }
        let goals = scoped.filter { $0.period != .daily }
        for goal in goals {
            let done = book.record(for: goal, on: endDay)?.completedAt.map { QuestDay($0, calendar: calendar) }
            if let done, inRange(done) { metrics.goalCompletions += 1 }
            if let deadline = goal.deadline, deadline < asOf, inRange(deadline),
               done.map({ $0 > deadline }) ?? true {
                metrics.missed.append(ReviewMissedGoal(id: goal.id, name: goal.title, deadline: deadline))
            }
        }
        metrics.missed += openProjectDeadlines(scope: scope).filter { $0.deadline < asOf && inRange($0.deadline) }
        metrics.missed.sort { $0.deadline < $1.deadline }
        let scopedRewards = scope.map { scope in
            Set(book.records.filter { byID[$0.questID]?.lifeProfileID == scope }.map { "quest-" + $0.id.uuidString })
                .union(study.sessions.filter { reviewSessionScope($0, quests: byID) == scope }.map { "study-" + $0.id.uuidString })
        }
        var baseline: [UUID: Int] = [:]
        var gains: [UUID: Int] = [:]
        for grant in progression.ledger where grant.active && grant.day <= endDay {
            if grant.day < startDay {
                for (id, xp) in grant.skillXP { baseline[id, default: 0] += xp }
            } else if scopedRewards?.contains(grant.id) ?? true {
                metrics.xp += grant.reward.xp
                metrics.gold += grant.reward.gold
                for (id, xp) in grant.skillXP { gains[id, default: 0] += xp }
            }
        }
        let scale = progression.settings.curveScale
        metrics.skillLevels = gains.reduce(0) { total, gain in
            let before = baseline[gain.key, default: 0]
            return total + LevelCurve.level(for: before + gain.value, scale: scale) - LevelCurve.level(for: before, scale: scale)
        }

        let profiles = Dictionary(uniqueKeysWithValues: book.lifeWorkspace.profiles.map { ($0.id, $0.name) })
        let projects = Dictionary(uniqueKeysWithValues: book.allProjects.map { ($0.id, $0.name) })
        let skills = Dictionary(uniqueKeysWithValues: progression.skills.map { ($0.id, $0.name) })
        var profileTime: [UUID?: Int] = [:]
        var projectTime: [UUID?: Int] = [:]
        var skillTime: [UUID?: Int] = [:]
        for session in sessions {
            profileTime[reviewSessionScope(session, quests: byID), default: 0] += session.seconds
            let project = session.taskFocus?.projectID ?? unanimous(session.quests.map { byID[$0]?.projectID })
            projectTime[project, default: 0] += session.seconds
            for (skill, weight) in session.weights where weight > 0 {
                skillTime[skill, default: 0] += session.seconds * weight / 100
            }
        }
        metrics.byProfile = breakdown(profileTime, names: profiles)
        metrics.byProject = breakdown(projectTime, names: projects)
        metrics.bySkill = breakdown(skillTime, names: skills)
        return metrics
    }

    private func openProjectDeadlines(scope: UUID?) -> [ReviewMissedGoal] {
        questBook.allProjects.filter {
            $0.status != .archived && $0.status != .completed && (scope == nil || $0.lifeProfileID == scope)
        }.flatMap { project in
            var rows: [ReviewMissedGoal] = []
            if let due = project.deadline {
                rows.append(ReviewMissedGoal(id: project.id, name: project.name, deadline: due))
            }
            rows += project.milestones.compactMap { item in
                guard !item.done, let due = item.due else { return nil }
                return ReviewMissedGoal(id: item.id, name: item.title, deadline: due)
            }
            return rows
        }
    }

    private func reviewSessionScope(_ session: StudySession, quests: [UUID: Quest]) -> UUID? {
        if let context = session.taskFocus { return context.lifeProfileID }
        return unanimous(session.quests.map { quests[$0]?.lifeProfileID })
    }

    private func unanimous(_ values: [UUID?]) -> UUID? {
        guard let first = values.first, let id = first, values.allSatisfy({ $0 == id }) else { return nil }
        return id
    }

    private func breakdown(_ quantities: [UUID?: Int], names: [UUID: String]) -> [ReviewBreakdown] {
        quantities.filter { $0.value > 0 }.map {
            ReviewBreakdown(id: $0.key, name: $0.key.flatMap { names[$0] } ?? "Unassigned", seconds: $0.value)
        }.sorted { $0.seconds == $1.seconds ? $0.name < $1.name : $0.seconds > $1.seconds }
    }
}
