import Foundation

struct WidgetQuest: Identifiable {
    let id: UUID
    let title: String
    let skills: String
    let xp: Int
    let complete: Bool
    let actionable: Bool
    let skipped: Bool
}

struct WidgetQuestData {
    let day: QuestDay
    let name: String
    let appearance: Appearance
    let level: Int
    /// Progress through the current level, from 0 to 1.
    let levelProgress: Double
    /// XP still needed for the next level, or nil at the level cap.
    let xpToNextLevel: Int?
    let health: Int?
    let quests: [WidgetQuest]
    let nextVisibilityChange: Date?
    let studySeconds: Int
    /// The nearest unfinished goal or project deadline within two weeks, such as “Finish course · in 3 days”.
    let nextDeadline: String?
    /// When a task was last completed today, so the widget character can celebrate it.
    let lastCompletion: Date?

    var completed: Int { quests.filter(\.complete).count }
    var open: [WidgetQuest] { quests.filter { !$0.complete && !$0.skipped } }
    var fraction: Double { quests.isEmpty ? 0 : Double(completed) / Double(quests.count) }
    /// Today's study time, such as “1h 5m” or “25m”.
    var studyText: String {
        let hours = studySeconds / 3_600, minutes = studySeconds % 3_600 / 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }
    var next: WidgetQuest? { quests.first { !$0.complete && !$0.skipped } }

    init(profile: Profile, at date: Date, calendar: Calendar = QuestDay.calendar) {
        day = QuestDay(date, calendar: calendar)
        name = profile.displayName
        appearance = profile.game.appearance
        level = profile.characterLevel
        let scale = profile.progression.settings.curveScale
        let floor = LevelCurve.threshold(level, scale: scale)
        let ceiling = LevelCurve.threshold(level + 1, scale: scale)
        if level < 99, ceiling > floor {
            levelProgress = min(1, max(0, Double(profile.cycleXP - floor) / Double(ceiling - floor)))
            xpToNextLevel = max(0, ceiling - profile.cycleXP)
        } else {
            levelProgress = 1
            xpToNextLevel = nil
        }
        health = profile.survivalEnabled ? profile.progression.health : nil
        let today = day
        let book = profile.questBook
        lastCompletion = book.records.filter { $0.status == .complete && $0.occurrence == today }.compactMap(\.completedAt).max()
        studySeconds = profile.study.sessions.filter { $0.day == today }.reduce(0) { $0 + $1.seconds }
        let goals: [(String, QuestDay)] = book.quests.compactMap { quest in
            guard quest.period != .daily, !quest.paused, !book.isPrivate(quest.id), let deadline = quest.deadline,
                  book.record(for: quest, on: today)?.status != .complete else { return nil }
            return (quest.title, deadline)
        } + book.allProjects.compactMap { project in
            guard project.status != .archived, !project.privateOnSystemSurfaces, let deadline = project.deadline else { return nil }
            return (project.name, deadline)
        }
        nextDeadline = goals.compactMap { title, deadline -> (String, Int)? in
            guard let days = today.distance(to: deadline, calendar: calendar), days <= 14 else { return nil }
            return (title, days)
        }.min { $0.1 < $1.1 }.map { title, days in
            title + " · " + (days < 0 ? "overdue" : days == 0 ? "today" : days == 1 ? "tomorrow" : "in \(days) days")
        }
        nextVisibilityChange = book.lifeWorkspace.profiles.filter {
            $0.hideOutsideHours && $0.workdays.contains(calendar.component(.weekday, from: date))
        }.flatMap { [$0.opensAt, $0.closesAt] }.compactMap { minute in
            calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date)
        }.filter { $0 > date }.min()
        quests = book.widgetTasks(book.agenda(book.quests, at: date, selectedOnly: false, calendar: calendar),
                                  on: today, calendar: calendar).compactMap { quest in
            guard !book.isPrivate(quest.id), quest.period == .daily, quest.isScheduled(on: today, calendar: calendar) else { return nil }
            let status = book.record(for: quest, on: today)?.status ?? .open
            guard status != .excused else { return nil }
            let names = profile.progression.skills.filter { (quest.skillWeights?[$0.id] ?? 0) > 0 }.map(\.name)
            return WidgetQuest(id: quest.id, title: quest.title, skills: names.joined(separator: ", "),
                               xp: profile.progression.settings.reward(for: quest).xp, complete: status == .complete,
                               actionable: status == .open && book.ready(quest, on: today, calendar: calendar), skipped: status == .skipped)
        }
    }
}

extension QuestDay {
    var widgetKey: String { "\(year)-\(month)-\(day)" }
}

extension ProfileStore {
    @discardableResult
    func completeFromWidget(_ id: UUID, expectedDay: String,
                            at date: Date = .now, calendar: Calendar = QuestDay.calendar) throws -> Profile {
        try update { profile in
            let day = QuestDay(date, calendar: calendar)
            guard expectedDay == day.widgetKey,
                  let quest = profile.questBook.quests.first(where: { $0.id == id }),
                  !profile.questBook.isPrivate(quest.id), quest.period == .daily, quest.isScheduled(on: day, calendar: calendar),
                  !profile.questBook.agenda([quest], at: date, selectedOnly: false, calendar: calendar).isEmpty,
                  (profile.questBook.record(for: quest, on: day)?.status ?? .open) == .open,
                  profile.questBook.ready(quest, on: day, calendar: calendar) else { return }
            try profile.questBook.setStatus(.complete, for: id, at: date, calendar: calendar)
            profile.reconcileGame(now: date)
        }
    }

    @discardableResult
    func controlStudyFromActivity(_ id: UUID, resume: Bool, at now: Date = .now) throws -> Profile {
        try update { profile in
            guard let active = profile.study.active, id == active.id, !active.waiting,
                  active.isPaused == resume else { return }
            profile.study.act(resume ? .resume : .pause, at: now)
            profile.reconcileGame(now: now)
        }
    }
}
