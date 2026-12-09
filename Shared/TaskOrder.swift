import Foundation

extension Quest {
    var flagged: Bool { priority || priorityLevel == .high || priorityLevel == .critical }
    /// A repeating daily task, such as a habit or routine, rather than a one-time task.
    var isEveryday: Bool { period == .daily && recurrence != .once && repeatOrigin == nil }
}

extension QuestBook {
    /// Orders daily tasks the way Home and the widgets list them. Tasks you arranged by hand come first, in your order.
    /// The rest follow automatically: timed tasks by time, then flagged tasks, then everything else in saved order.
    func ordered(_ tasks: [Quest]) -> [Quest] {
        var rank: [UUID: Int] = [:]
        for (index, id) in (taskOrder ?? []).enumerated() where rank[id] == nil { rank[id] = index }
        return tasks.enumerated().sorted { left, right in
            switch (rank[left.element.id], rank[right.element.id]) {
            case let (lhs?, rhs?): return lhs < rhs
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil):
                return Self.automaticOrder(left.element, right.element) ?? (left.offset < right.offset)
            }
        }.map(\.element)
    }

    /// Timed before untimed, earlier times first, then flagged before unflagged. Nil when the two tie.
    static func automaticOrder(_ lhs: Quest, _ rhs: Quest) -> Bool? {
        switch (lhs.time, rhs.time) {
        case let (left?, right?): left == right ? nil : left < right
        case (.some, nil): true
        case (nil, .some): false
        case (nil, nil): lhs.flagged == rhs.flagged ? nil : lhs.flagged
        }
    }

    /// Saves `ids` as the top of your manual order. Tasks you ranked before that aren't in `ids`, such as ones
    /// not scheduled today, keep their relative order below them. Unknown and repeated IDs are dropped.
    mutating func setTaskOrder(_ ids: [UUID]) {
        let known = Set(quests.map(\.id))
        var seen = Set<UUID>()
        let front = ids.filter { known.contains($0) && seen.insert($0).inserted }
        let rest = (taskOrder ?? []).filter { known.contains($0) && seen.insert($0).inserted }
        let order = front + rest
        taskOrder = order.isEmpty ? nil : order
    }

    /// Moves one task within a visible list, such as today's open tasks, and saves the result as your order.
    /// Returns false when the task isn't in the list or is already at that end.
    @discardableResult
    mutating func shiftTask(_ id: UUID, in list: [UUID], to position: TaskShift) -> Bool {
        guard let index = list.firstIndex(of: id) else { return false }
        var ids = list
        let target: Int
        switch position {
        case .up: target = index - 1
        case .down: target = index + 1
        case .top: target = 0
        }
        guard target != index, ids.indices.contains(target) else { return false }
        ids.remove(at: index)
        ids.insert(id, at: target)
        setTaskOrder(ids)
        return true
    }

    /// Moves rows the way a list's drag gesture reports them and saves the result as your order.
    mutating func moveTasks(in list: [UUID], fromOffsets source: IndexSet, toOffset destination: Int) {
        guard !source.isEmpty, source.allSatisfy(list.indices.contains),
              (0...list.count).contains(destination) else { return }
        let moving = source.map { list[$0] }
        var ids = list
        for index in source.sorted(by: >) { ids.remove(at: index) }
        let insertion = destination - source.filter { $0 < destination }.count
        ids.insert(contentsOf: moving, at: insertion)
        setTaskOrder(ids)
    }

    /// Tasks for the Home Screen and Lock Screen widgets, in your order. When any of the day's tasks is chosen to show
    /// on widgets, only the chosen ones appear; otherwise every task does.
    func widgetTasks(_ tasks: [Quest], on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> [Quest] {
        let chosen = tasks.filter { $0.showOnWidgets == true && $0.period == .daily && $0.isScheduled(on: day, calendar: calendar) }
        return ordered(chosen.isEmpty ? tasks : chosen)
    }

    mutating func setShowOnWidgets(_ on: Bool, taskID: UUID) throws {
        guard let index = quests.firstIndex(where: { $0.id == taskID && $0.period == .daily }) else { throw QuestError.missing }
        quests[index].showOnWidgets = on ? true : nil
    }

    /// Forgets your manual order so tasks sort automatically again.
    mutating func resetTaskOrder() { taskOrder = nil }
}

enum TaskShift {
    case up, down, top
}
