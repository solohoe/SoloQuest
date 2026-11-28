import AppIntents
import Foundation

/// A task Siri and Shortcuts can name, offering today's open tasks and current goals.
struct TaskEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Task"
    static let defaultQuery = TaskEntityQuery()

    let id: UUID
    let title: String
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(detail)")
    }
}

struct TaskEntityQuery: EntityStringQuery {
    private func candidates() -> [TaskEntity] {
        guard let profile = try? ProfileStore.forApp().read() else { return [] }
        let book = profile.questBook
        let day = QuestDay()
        return book.quests.filter { quest in
            !quest.paused && !book.isPrivate(quest.id) && quest.isScheduled(on: day) &&
                (book.record(for: quest, on: day)?.status ?? .open) == .open
        }.map { TaskEntity(id: $0.id, title: $0.title, detail: $0.period == .daily ? "Today" : $0.period.title + " goal") }
    }

    func entities(for identifiers: [UUID]) async throws -> [TaskEntity] {
        candidates().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [TaskEntity] {
        candidates()
    }

    func entities(matching string: String) async throws -> [TaskEntity] {
        let needle = string.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return candidates().filter {
            $0.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).contains(needle)
        }
    }
}

struct CompleteTask: AppIntent {
    static let title: LocalizedStringResource = "Complete Task"
    static let description = IntentDescription("Mark one of today's SoloQuest tasks or goals as done.")

    @Parameter(title: "Task") var task: TaskEntity

    static var parameterSummary: some ParameterSummary { Summary("Complete \(\.$task)") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = ProfileStore.forApp()
        let before = try store.read()
        let after = try store.update { profile in
            try profile.questBook.setStatus(.complete, for: task.id)
            profile.reconcileGame()
        }
        WidgetRefresh.quests()
        NotificationCenter.default.post(name: .soloQuestStudyIntent, object: nil)
        let xp = after.progression.xp - before.progression.xp
        let reply = xp > 0 ? "Done: \(task.title). +\(xp) XP." : "Done: \(task.title)."
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct TodaySummary: AppIntent {
    static let title: LocalizedStringResource = "What's Left Today"
    static let description = IntentDescription("Hear how many tasks are done, what's next and today's study time.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let profile = try ProfileStore.forApp().read()
        let book = profile.questBook
        let day = QuestDay()
        let tasks = book.visible(.daily, today: day).filter { book.record(for: $0, on: day)?.status != .excused }
        let open = tasks.filter { (book.record(for: $0, on: day)?.status ?? .open) == .open }
        let done = tasks.count - open.count
        let minutes = profile.study.sessions.filter { $0.day == day }.reduce(0) { $0 + $1.seconds } / 60
        var parts: [String] = []
        if tasks.isEmpty {
            parts.append("Nothing is scheduled today.")
        } else if open.isEmpty {
            parts.append("All \(tasks.count) tasks are done. Nice work.")
        } else {
            parts.append("\(done) of \(tasks.count) tasks done.")
            let next = open.sorted { ($0.time ?? 9_999) < ($1.time ?? 9_999) }.first { !book.isPrivate($0.id) }
            if let next { parts.append("Next up: \(next.title).") }
        }
        if minutes > 0 { parts.append("You've studied \(minutes) minutes today.") }
        return .result(dialog: IntentDialog(stringLiteral: parts.joined(separator: " ")))
    }
}
