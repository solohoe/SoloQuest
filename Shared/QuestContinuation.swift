import Foundation

enum QuestMoveReason: String, Codable {
    case continueWork, reschedule
    var title: String { self == .continueWork ? "Continued" : "Rescheduled" }
}

struct QuestMove: Codable, Equatable, Identifiable {
    var id = UUID()
    var recordID: UUID
    var from: QuestDay
    var to: QuestDay
    var changed: Date
    var reason: QuestMoveReason
}

/// A request to continue one day's occurrence of a task on the next day if it isn't finished.
struct QuestCarry: Codable, Equatable {
    var questID: UUID
    var day: QuestDay
}

enum UnfinishedPolicy: String, Codable, CaseIterable, Identifiable {
    case fresh, nextDay, nextScheduled, skip, excuse
    var id: Self { self }
    /// Whether an unfinished occurrence moves forward instead of being left behind.
    var carries: Bool { self == .nextDay || self == .nextScheduled }
    var title: String {
        switch self {
        case .fresh: "Keep history and start fresh"
        case .nextDay: "Continue tomorrow"
        case .nextScheduled: "Continue on the next scheduled date"
        case .skip: "Mark skipped"
        case .excuse: "Mark excused"
        }
    }
}

extension Quest {
    func move(on day: QuestDay) -> QuestMove? {
        occurrenceMoves?.last { $0.from == day || $0.to == day }
    }

    func creditDay(from source: QuestDay) -> QuestDay {
        (occurrenceMoves ?? []).reduce(source) { day, move in day == move.from ? move.to : day }
    }

    func wasPlanned(on day: QuestDay, calendar: Calendar) -> Bool {
        move(on: day) != nil || isScheduled(on: day, calendar: calendar)
    }
}

extension QuestBook {
    mutating func moveTask(_ id: UUID, from source: QuestDay, to destination: QuestDay,
                           reason: QuestMoveReason, at now: Date = .now,
                           calendar: Calendar = QuestDay.calendar) throws {
        guard let index = quests.firstIndex(where: { $0.id == id && $0.period == .daily }) else {
            throw QuestError.missing
        }
        let quest = quests[index]
        let today = QuestDay(now, calendar: calendar)
        guard destination >= today, destination != source,
              reason == .reschedule || destination > source else { throw QuestError.moveDate }
        if let prior = quest.move(on: source), prior.from == source, prior.to == destination { return }
        guard quest.isScheduled(on: source, calendar: calendar) else { throw QuestError.inactive }
        guard (record(for: quest, on: source)?.status ?? .open) == .open else { throw QuestError.finished }
        guard record(for: quest, on: destination) == nil, quest.move(on: destination) == nil,
              !(studyCredits ?? []).contains(where: { $0.questID == id && $0.occurrence == destination }) else {
            throw QuestError.moveConflict
        }

        var item = record(for: quest, on: source)
            ?? QuestRecord(questID: id, occurrence: source, title: quest.title, updated: now)
        item.occurrence = destination
        item.updated = now
        let move = QuestMove(recordID: item.id, from: source, to: destination, changed: now, reason: reason)
        quests[index].occurrenceMoves = (quest.occurrenceMoves ?? []) + [move]
        if let index = records.firstIndex(where: { $0.id == item.id }) {
            records[index] = item
        } else {
            records.append(item)
        }
    }

    @discardableResult
    mutating func handleUnfinished(at now: Date = .now, calendar: Calendar = QuestDay.calendar) -> Bool {
        let today = QuestDay(now, calendar: calendar)
        guard let previous = unfinishedCheckedThrough else {
            unfinishedCheckedThrough = today
            return false
        }
        guard previous < today else { return false }
        unfinishedCheckedThrough = today
        var moved = false
        let profiles = Dictionary(uniqueKeysWithValues: lifeWorkspace.profiles.map { ($0.id, $0) })
        let requests = carryRequests ?? []
        defer {
            // Requests for days that have ended are used up, whether or not the task was finished.
            let remaining = (carryRequests ?? []).filter { $0.day >= today }
            carryRequests = remaining.isEmpty ? nil : remaining
        }
        for quest in quests where quest.period == .daily && !quest.paused {
            var policy = unfinishedPolicy(for: quest, profiles: profiles)
            // Continue tomorrow on a day that has now ended carries that occurrence whatever the policy says.
            let requested = requests.filter { $0.questID == quest.id && $0.day < today }.map(\.day)
                .filter { day in
                    quest.isScheduled(on: day, calendar: calendar) && (record(for: quest, on: day)?.status ?? .open) == .open
                }.max()
            if requested != nil { policy = .nextDay }
            guard policy != .fresh else { continue }

            // A saved, unfinished occurrence takes precedence over an empty one.
            let oldestTracked = records.filter { item in
                guard item.questID == quest.id, item.status == .open, let day = item.occurrence else { return false }
                return day < today && quest.isScheduled(on: day, calendar: calendar)
            }.compactMap(\.occurrence).min()

            var candidate = requested ?? oldestTracked
            if candidate == nil, let start = today.date(in: calendar) {
                var cursor = start
                while let priorDate = calendar.date(byAdding: .day, value: -1, to: cursor), priorDate < cursor {
                    let day = QuestDay(priorDate, calendar: calendar)
                    if day < previous { break }
                    if quest.isScheduled(on: day, calendar: calendar),
                       (record(for: quest, on: day)?.status ?? .open) == .open {
                        candidate = day
                        break
                    }
                    cursor = priorDate
                }
            }
            guard let source = candidate else { continue }

            switch policy {
            case .fresh: break
            case .skip, .excuse:
                try? setStatus(policy == .skip ? .skipped : .excused, for: quest.id, at: now,
                               calendar: calendar, dayOverride: source)
            case .nextDay, .nextScheduled:
                let alreadyCarried = records.contains { item in
                    guard item.questID == quest.id, item.status == .open, let day = item.occurrence,
                          day >= today, let move = quest.move(on: day) else { return false }
                    return move.to == day
                }
                guard !alreadyCarried else { continue }
                let destination: QuestDay?
                if policy == .nextDay {
                    destination = today
                } else {
                    destination = nextAvailable(for: quest, from: today, calendar: calendar)
                }
                if let destination {
                    if (try? moveTask(quest.id, from: source, to: destination, reason: .continueWork, at: now,
                                      calendar: calendar)) != nil { moved = true }
                }
            }
        }
        return moved
    }

    /// Whether this day's occurrence will continue tomorrow if it isn't finished by the end of the day.
    func continuesTomorrow(_ quest: Quest, on day: QuestDay) -> Bool {
        carryRequests?.contains { $0.questID == quest.id && $0.day == day } ?? false
    }

    /// Marks a day's occurrence to continue tomorrow, with its progress, if it's still unfinished when the day ends.
    /// It stays on its day until then, so you can keep working on it.
    mutating func setContinuesTomorrow(_ on: Bool, taskID: UUID, on day: QuestDay,
                                       calendar: Calendar = QuestDay.calendar) throws {
        guard let quest = quests.first(where: { $0.id == taskID && $0.period == .daily }) else { throw QuestError.missing }
        guard !on || (quest.isScheduled(on: day, calendar: calendar) && !quest.paused) else { throw QuestError.inactive }
        var list = carryRequests ?? []
        list.removeAll { $0.questID == taskID && $0.day == day }
        if on { list.append(QuestCarry(questID: taskID, day: day)) }
        carryRequests = list.isEmpty ? nil : list
    }

    /// The policy a task follows when it has no setting of its own: its project's, then its life profile's, then the global default.
    func inheritedUnfinishedPolicy(for quest: Quest, profiles: [UUID: LifeProfile]? = nil) -> UnfinishedPolicy {
        var profile: LifeProfile?
        if let id = quest.lifeProfileID {
            if let profiles { profile = profiles[id] } else { profile = lifeWorkspace.profiles.first { $0.id == id } }
        }
        return project(for: quest)?.unfinishedPolicy ?? profile?.unfinishedPolicy ?? defaultUnfinishedPolicy ?? .fresh
    }

    func unfinishedPolicy(for quest: Quest, profiles: [UUID: LifeProfile]? = nil) -> UnfinishedPolicy {
        quest.unfinishedPolicy ?? inheritedUnfinishedPolicy(for: quest, profiles: profiles)
    }

    /// Whether an unfinished occurrence keeps moving forward each day until it is checked off.
    func keepsUntilDone(_ quest: Quest) -> Bool {
        quest.period == .daily && unfinishedPolicy(for: quest).carries
    }

    /// Turns keep until done on or off for a task, deferring to the inherited policy when it already matches.
    func setKeepsUntilDone(_ on: Bool, for quest: inout Quest) {
        let inherited = inheritedUnfinishedPolicy(for: quest).carries
        if on {
            quest.unfinishedPolicy = inherited ? nil : .nextDay
        } else {
            quest.unfinishedPolicy = inherited ? .fresh : nil
        }
    }

    mutating func setKeepsUntilDone(_ on: Bool, forTask id: UUID) throws {
        guard let index = quests.firstIndex(where: { $0.id == id && $0.period == .daily }) else { throw QuestError.missing }
        var quest = quests[index]
        setKeepsUntilDone(on, for: &quest)
        quests[index] = quest
    }

    /// The day an occurrence shown on `day` was first planned, when it has been carried forward unfinished.
    func carriedFrom(_ quest: Quest, on day: QuestDay) -> QuestDay? {
        guard let item = record(for: quest, on: day) else { return nil }
        let origin = (quest.occurrenceMoves ?? [])
            .filter { $0.recordID == item.id && $0.reason == .continueWork }
            .map(\.from).min()
        return origin.flatMap { $0 < day ? $0 : nil }
    }

    func nextAvailable(for quest: Quest, from day: QuestDay, calendar: Calendar) -> QuestDay? {
        guard let base = day.date(in: calendar) else { return nil }
        for offset in 0...quest.recurrenceHorizon {
            guard let date = calendar.date(byAdding: .day, value: offset, to: base) else { return nil }
            let candidate = QuestDay(date, calendar: calendar)
            if quest.isScheduled(on: candidate, calendar: calendar),
               record(for: quest, on: candidate) == nil, quest.move(on: candidate) == nil {
                return candidate
            }
        }
        return nil
    }
}
