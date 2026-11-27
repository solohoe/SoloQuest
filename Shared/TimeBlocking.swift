import Foundation

struct TimeBlock: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var day = QuestDay()
    var startMinute = 9 * 60
    var minutes = 30
    var recurrence: Recurrence = .once
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var ends: QuestDay?
    var taskID: UUID?
    var projectID: UUID?
    var lifeProfileID: UUID?
    var notes = ""

    func occurs(on date: QuestDay, calendar: Calendar = QuestDay.calendar) -> Bool {
        let rule = ScheduleRevision(effective: day, start: day, recurrence: recurrence, weekdays: weekdays,
                                    interval: 1, paused: false, options: RecurrenceOptions(end: ends))
        return rule.includes(date, calendar: calendar)
    }

    static func clock(_ minute: Int, on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> Date? {
        guard let date = day.date(in: calendar) else { return nil }
        if minute == 1_440 { return calendar.date(byAdding: .day, value: 1, to: date) }
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date)
    }
}

enum BlockError: LocalizedError {
    case title, duration, repeatRule, task

    var errorDescription: String? {
        switch self {
        case .title: "Enter a time block title or choose a linked task."
        case .duration: "The block must start and end on the same day, or end at midnight."
        case .repeatRule: "Check the selected weekdays and recurrence end date."
        case .task: "The linked task or project is unavailable."
        }
    }
}

struct CalendarDeadline: Identifiable {
    let id: UUID
    let title: String
    let label: String
    var questID: UUID?
}

struct CalendarDayPlan {
    var day: QuestDay
    var blocks: [TimeBlock]
    var unscheduled: [Quest]
    var deadlines: [CalendarDeadline]
}

extension QuestBook {
    var timeBlocks: [TimeBlock] { calendarBlocks ?? [] }

    func validatedBlock(_ input: TimeBlock) throws -> TimeBlock {
        var block = input
        block.title = block.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (0..<1440).contains(block.startMinute), (1...1440 - block.startMinute).contains(block.minutes)
        else { throw BlockError.duration }
        guard block.ends.map({ $0 >= block.day }) ?? true,
              block.recurrence != .weekdays || (!block.weekdays.isEmpty && block.weekdays.allSatisfy { (1...7).contains($0) }) else {
            throw BlockError.repeatRule
        }
        if let taskID = block.taskID {
            guard let task = quests.first(where: { $0.id == taskID }) else { throw BlockError.task }
            if block.title.isEmpty { block.title = task.title }
            block.projectID = task.projectID
            block.lifeProfileID = task.lifeProfileID
        } else if let id = block.projectID {
            guard let project = allProjects.first(where: { $0.id == id }) else { throw BlockError.task }
            block.lifeProfileID = project.lifeProfileID
        }
        guard !block.title.isEmpty else { throw BlockError.title }
        return block
    }

    mutating func saveBlock(_ input: TimeBlock) throws {
        let block = try validatedBlock(input)
        var blocks = timeBlocks
        if let index = blocks.firstIndex(where: { $0.id == block.id }) {
            blocks[index] = block
        } else {
            blocks.append(block)
        }
        calendarBlocks = blocks
    }

    mutating func removeBlock(_ id: UUID) {
        calendarBlocks = timeBlocks.filter { $0.id != id }
    }

    func calendarPlan(on day: QuestDay, projectID: UUID? = nil,
                      calendar: Calendar = QuestDay.calendar) -> CalendarDayPlan {
        let tasks = Dictionary(uniqueKeysWithValues: quests.map { ($0.id, $0) })
        let blocks = timeBlocks.filter { block in
            let task = block.taskID.flatMap { tasks[$0] }
            let project = task?.projectID ?? block.projectID
            let scope = task?.lifeProfileID ?? block.lifeProfileID
            return (projectID == nil || projectID == project) &&
                (projectID != nil || matchesLifeProfile(scope)) &&
                block.occurs(on: day, calendar: calendar)
        }.sorted {
            $0.startMinute == $1.startMinute ? $0.id.uuidString < $1.id.uuidString : $0.startMinute < $1.startMinute
        }
        let scheduled = Set(blocks.compactMap(\.taskID))
        let matching = quests.filter {
            (projectID == nil || $0.projectID == projectID) &&
                (projectID != nil || matchesLifeProfile($0.lifeProfileID))
        }
        let unscheduled = matching.filter {
            $0.period == .daily && $0.isScheduled(on: day, calendar: calendar) && !scheduled.contains($0.id) &&
                (record(for: $0, on: day)?.status ?? .open) == .open
        }
        var deadlines = matching.filter { $0.deadline == day && $0.period != .daily }.map {
            CalendarDeadline(id: $0.id, title: $0.title, label: $0.period.title + " goal", questID: $0.id)
        }
        for project in allProjects where (projectID == nil || project.id == projectID) &&
            (projectID != nil || matchesLifeProfile(project.lifeProfileID)) && project.status != .archived {
            if project.deadline == day {
                deadlines.append(CalendarDeadline(id: project.id, title: project.name, label: "Project"))
            }
            for milestone in project.milestones where milestone.due == day {
                deadlines.append(CalendarDeadline(id: milestone.id, title: milestone.title, label: project.name))
            }
        }
        return CalendarDayPlan(day: day, blocks: blocks, unscheduled: unscheduled, deadlines: deadlines)
    }

    func freeWorkMinutes(on day: QuestDay, profile: LifeProfile, after currentMinute: Int) -> Int {
        let start = max(currentMinute, profile.opensAt)
        guard profile.closesAt > start else { return 0 }
        let blocks = calendarPlan(on: day).blocks
        var cursor = start
        var free = 0
        for block in blocks {
            let end = min(profile.closesAt, block.startMinute + block.minutes)
            if end <= cursor { continue }
            let next = min(profile.closesAt, max(cursor, block.startMinute))
            free += next - cursor
            cursor = end
        }
        return free + profile.closesAt - cursor
    }
}

extension StudyBook {
    func trackedSeconds(for taskID: UUID, on day: QuestDay? = nil) -> Int {
        sessions.filter { $0.quests.contains(taskID) && (day == nil || $0.day == day) }
            .reduce(0) { $0 + $1.seconds }
    }
}
