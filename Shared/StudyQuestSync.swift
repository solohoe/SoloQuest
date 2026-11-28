import Foundation

extension QuestBook {
    mutating func syncStudy(_ sessions: [StudySession], now: Date = .now, calendar: Calendar = QuestDay.calendar) {
        let definitions = Dictionary(uniqueKeysWithValues: quests.map { ($0.id, $0) })
        let previous = studyCredits ?? []
        let next = sessions.flatMap { session in
            session.quests.sorted { $0.uuidString < $1.uuidString }.compactMap { id -> StudyQuestCredit? in
                let selectedDay = session.taskFocus?.taskID == id ? session.taskFocus?.occurrence : nil
                let source = selectedDay ?? session.day
                guard let quest = definitions[id], quest.measure == .duration,
                      quest.start <= source || quest.move(on: source)?.to == source else { return nil }
                return StudyQuestCredit(questID: id, occurrence: quest.period == .daily ? quest.creditDay(from: source) : nil,
                                        day: session.day, ended: session.ended, seconds: session.seconds)
            }
        }
        guard previous != next else { return }
        struct Key: Hashable {
            var id: UUID
            var occurrence: QuestDay?
        }
        let before = Dictionary(grouping: previous, by: { Key(id: $0.questID, occurrence: $0.occurrence) })
        let after = Dictionary(grouping: next, by: { Key(id: $0.questID, occurrence: $0.occurrence) })
        studyCredits = next
        let today = QuestDay(now, calendar: calendar)
        let order: [QuestPeriod: Int] = [.daily: 0, .weekly: 1, .monthly: 2, .yearly: 3]
        let keys = Set(before.keys).union(after.keys).sorted { left, right in
            let a = definitions[left.id].map { order[$0.period] ?? 0 } ?? 0
            let b = definitions[right.id].map { order[$0.period] ?? 0 } ?? 0
            if a != b { return a < b }
            if left.occurrence != right.occurrence {
                return (left.occurrence ?? today) < (right.occurrence ?? today)
            }
            return left.id.uuidString < right.id.uuidString
        }
        for key in keys where before[key] != after[key] {
            guard let quest = definitions[key.id] else { continue }
            let newest = after[key]?.max { $0.ended < $1.ended }
            let day = key.occurrence ?? today
            let item = record(for: quest, on: day)
            if item?.completedByStudy == true && !ready(quest, on: day, calendar: calendar) {
                try? setStatus(.open, for: key.id, at: now, calendar: calendar, dayOverride: day, study: true)
            } else if day <= today, let newest, (item?.status ?? .open) == .open, ready(quest, on: day, calendar: calendar) {
                try? setStatus(.complete, for: key.id, at: newest.ended, calendar: calendar,
                               dayOverride: day, study: true)
            }
        }
    }
}
