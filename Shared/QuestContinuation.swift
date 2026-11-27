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

enum UnfinishedPolicy: String, Codable, CaseIterable, Identifiable {
    case fresh, nextDay, nextScheduled, skip, excuse
    var id: Self { self }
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
        for quest in quests where quest.period == .daily && !quest.paused {
            let localDefault = quest.lifeProfileID.flatMap { profiles[$0]?.unfinishedPolicy }
            let policy = quest.unfinishedPolicy ?? localDefault ?? defaultUnfinishedPolicy ?? .fresh
            guard policy != .fresh else { continue }

            // A saved, unfinished occurrence takes precedence over an empty one.
            let oldestTracked = records.filter { item in
                guard item.questID == quest.id, item.status == .open, let day = item.occurrence else { return false }
                return day < today && quest.isScheduled(on: day, calendar: calendar)
            }.compactMap(\.occurrence).min()

            var candidate = oldestTracked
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

    private func nextAvailable(for quest: Quest, from day: QuestDay, calendar: Calendar) -> QuestDay? {
        guard let base = day.date(in: calendar) else { return nil }
        let horizon = quest.recurrence == .intervalMonths ? max(366, quest.interval * 31)
            : quest.recurrence == .intervalWeeks ? max(366, quest.interval * 7) : 366
        for offset in 0...horizon {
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
