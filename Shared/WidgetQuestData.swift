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
    let health: Int?
    let quests: [WidgetQuest]
    let nextVisibilityChange: Date?

    var completed: Int { quests.filter(\.complete).count }
    var next: WidgetQuest? { quests.first { !$0.complete && !$0.skipped } }

    init(profile: Profile, at date: Date, calendar: Calendar = QuestDay.calendar) {
        day = QuestDay(date, calendar: calendar)
        name = profile.displayName
        appearance = profile.game.appearance
        level = LevelCurve.level(for: profile.progression.xp, scale: profile.progression.settings.curveScale)
        health = profile.survivalEnabled ? profile.progression.health : nil
        let today = day
        let book = profile.questBook
        nextVisibilityChange = book.lifeWorkspace.profiles.filter {
            $0.hideOutsideHours && $0.workdays.contains(calendar.component(.weekday, from: date))
        }.flatMap { [$0.opensAt, $0.closesAt] }.compactMap { minute in
            calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date)
        }.filter { $0 > date }.min()
        quests = book.agenda(book.quests, at: date, selectedOnly: false, calendar: calendar).compactMap { quest in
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
