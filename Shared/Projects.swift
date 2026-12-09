import Foundation

enum ProjectStatus: String, Codable, CaseIterable, Identifiable {
    case notStarted, inProgress, waiting, blocked, completed, archived
    var id: Self { self }
    var title: String {
        switch self {
        case .notStarted: "Not started"
        case .inProgress: "In progress"
        default: rawValue.capitalized
        }
    }
}

enum ProjectPriority: String, Codable, CaseIterable, Identifiable {
    case low, medium, high, critical
    var id: Self { self }
}

struct ProjectColumn: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
}

struct ProjectMilestone: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var due: QuestDay?
    var done = false
}

struct TaskProject: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var details = ""
    var notes = ""
    var lifeProfileID: UUID?
    var start = QuestDay()
    var deadline: QuestDay?
    var priority: ProjectPriority = .medium
    var status: ProjectStatus = .notStarted
    var pinned = false
    var privateOnSystemSurfaces = false
    var estimateMinutes = 0
    var skillIDs: Set<UUID> = []
    var bossID: UUID?
    var unfinishedPolicy: UnfinishedPolicy?
    var columns = [ProjectColumn(name: "To do"), ProjectColumn(name: "In progress"),
                   ProjectColumn(name: "Waiting"), ProjectColumn(name: "Done")]
    var milestones: [ProjectMilestone] = []
    /// A simple list of things to do someday, such as prints to make next. Items aren't scheduled and give no rewards.
    var listItems: [ProjectListItem]?
}

struct ProjectListItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var notes = ""
    var done = false
    var created: Date
    var completed: Date?
}

enum ProjectError: LocalizedError {
    case title, date, board, missing, dependency, cycle, blocked

    var errorDescription: String? {
        switch self {
        case .title: "Enter a project name."
        case .date: "Use a deadline on or after the project start."
        case .board: "Give each board column a unique, nonempty name."
        case .missing: "The project or column is unavailable."
        case .dependency: "Prerequisites must belong to the same project. Remove dependencies before moving linked tasks."
        case .cycle: "This prerequisite would create a dependency loop."
        case .blocked: "Complete this task’s prerequisites first."
        }
    }
}

extension QuestBook {
    var allProjects: [TaskProject] { projects ?? [] }

    func project(for quest: Quest) -> TaskProject? {
        allProjects.first { $0.id == quest.projectID }
    }

    func isPrivate(_ questID: UUID) -> Bool {
        guard let quest = quests.first(where: { $0.id == questID }) else { return false }
        return project(for: quest)?.privateOnSystemSurfaces == true
    }

    mutating func saveProject(_ input: TaskProject) throws {
        var project = input
        project.name = project.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !project.name.isEmpty else { throw ProjectError.title }
        guard project.deadline.map({ $0 >= project.start }) ?? true else { throw ProjectError.date }
        project.columns = project.columns.map { column in
            ProjectColumn(id: column.id, name: column.name.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let names = project.columns.map { $0.name.lowercased() }
        guard !names.isEmpty, !names.contains(""), Set(names).count == names.count,
              Set(project.columns.map(\.id)).count == names.count else { throw ProjectError.board }
        project.milestones = project.milestones.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        project.estimateMinutes = min(1_000_000, max(0, project.estimateMinutes))
        var projects = allProjects
        if let index = projects.firstIndex(where: { $0.id == project.id }) { projects[index] = project }
        else { projects.append(project) }
        self.projects = projects
        let validColumns = Set(project.columns.map(\.id))
        for index in quests.indices where quests[index].projectID == project.id {
            if let column = quests[index].projectColumnID, !validColumns.contains(column) {
                quests[index].projectColumnID = nil
            }
        }
    }

    mutating func moveOnBoard(_ taskID: UUID, projectID: UUID, columnID: UUID) throws {
        guard let project = allProjects.first(where: { $0.id == projectID }),
              project.columns.contains(where: { $0.id == columnID }),
              let index = quests.firstIndex(where: { $0.id == taskID && $0.projectID == projectID }) else {
            throw ProjectError.missing
        }
        quests[index].projectColumnID = columnID
    }

    func validateDependencies(_ task: Quest) throws {
        if let id = task.projectID {
            guard allProjects.contains(where: { $0.id == id }) else { throw ProjectError.missing }
        }
        let required = task.prerequisiteIDs ?? []
        if required.contains(task.id) { throw ProjectError.cycle }
        if !required.isEmpty {
            guard let projectID = task.projectID,
                  required.allSatisfy({ id in quests.contains { $0.id == id && $0.projectID == projectID } }) else {
                throw ProjectError.dependency
            }
        }
        if quests.contains(where: { other in
            other.id != task.id && other.prerequisiteIDs?.contains(task.id) == true && other.projectID != task.projectID
        }) { throw ProjectError.dependency }

        guard !required.isEmpty else { return }
        let byID = Dictionary(uniqueKeysWithValues: quests.map { ($0.id, $0) })
        var pending = Array(required)
        var seen = Set<UUID>()
        while let id = pending.popLast() {
            if id == task.id { throw ProjectError.cycle }
            guard seen.insert(id).inserted, let next = byID[id]?.prerequisiteIDs else { continue }
            pending.append(contentsOf: next)
        }
    }

    func unmetPrerequisites(_ quest: Quest, on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> [Quest] {
        guard let required = quest.prerequisiteIDs, !required.isEmpty else { return [] }
        return quests.filter { candidate in
            required.contains(candidate.id) && !projectTaskComplete(candidate, on: day, calendar: calendar)
        }
    }

    func projectTaskComplete(_ task: Quest, on day: QuestDay, calendar: Calendar = QuestDay.calendar) -> Bool {
        if task.period != .daily || task.isScheduled(on: day, calendar: calendar) {
            return record(for: task, on: day)?.status == .complete
        }
        let latest = records.filter { record in
            record.questID == task.id && record.occurrence.map { $0 <= day } == true
        }.max { ($0.occurrence ?? day) < ($1.occurrence ?? day) }
        return latest?.status == .complete
    }
}

struct ProjectProgress {
    let done: Int
    let total: Int
    let plannedMinutes: Int
    let trackedSeconds: Int
}

extension Profile {
    func projectProgress(_ project: TaskProject, on day: QuestDay) -> ProjectProgress {
        let tasks = questBook.quests.filter { $0.projectID == project.id }
        let ids = Set(tasks.map(\.id))
        return ProjectProgress(
            done: tasks.filter { questBook.projectTaskComplete($0, on: day) }.count + project.milestones.filter(\.done).count,
            total: tasks.count + project.milestones.count,
            plannedMinutes: project.estimateMinutes > 0 ? project.estimateMinutes : tasks.reduce(0) { $0 + ($1.estimatedMinutes ?? 0) },
            trackedSeconds: study.sessions.filter { session in
                if let context = session.taskFocus { return context.projectID == project.id }
                return !session.quests.isDisjoint(with: ids)
            }.reduce(0) { $0 + $1.seconds }
        )
    }
}

extension QuestBook {
    /// Adds an item to a project's list, such as "Print a phone stand" on a 3D printing project.
    @discardableResult
    mutating func addListItem(_ title: String, to projectID: UUID, at now: Date = .now) throws -> ProjectListItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let item = ProjectListItem(title: String(trimmed.prefix(500)), created: now)
        try changeList(projectID) { items in
            guard items.count < 5_000 else { return }
            items.append(item)
        }
        return item
    }

    mutating func setListItem(_ itemID: UUID, done: Bool, in projectID: UUID, at now: Date = .now) throws {
        try changeList(projectID) { items in
            guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
            items[index].done = done
            items[index].completed = done ? now : nil
        }
    }

    mutating func renameListItem(_ itemID: UUID, title: String, notes: String, in projectID: UUID) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProjectError.title }
        try changeList(projectID) { items in
            guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
            items[index].title = String(trimmed.prefix(500))
            items[index].notes = String(notes.prefix(8_000))
        }
    }

    mutating func removeListItems(_ ids: Set<UUID>, from projectID: UUID) throws {
        try changeList(projectID) { items in items.removeAll { ids.contains($0.id) } }
    }

    /// Reorders the open items, keeping finished ones after them.
    mutating func moveListItems(in projectID: UUID, fromOffsets source: IndexSet, toOffset destination: Int) throws {
        try changeList(projectID) { items in
            var open = items.filter { !$0.done }
            guard !source.isEmpty, source.allSatisfy(open.indices.contains), (0...open.count).contains(destination) else { return }
            let moving = source.map { open[$0] }
            for index in source.sorted(by: >) { open.remove(at: index) }
            open.insert(contentsOf: moving, at: destination - source.filter { $0 < destination }.count)
            items = open + items.filter(\.done)
        }
    }

    /// Turns a list item into a one-time task for a day in the same project, and checks the item off the list.
    @discardableResult
    mutating func scheduleListItem(_ itemID: UUID, in projectID: UUID, on day: QuestDay, today: QuestDay = QuestDay(),
                                   at now: Date = .now) throws -> Quest {
        guard let project = allProjects.first(where: { $0.id == projectID }),
              let item = project.listItems?.first(where: { $0.id == itemID }), !item.done else { throw ProjectError.missing }
        var task = Quest()
        task.title = item.title
        task.notes = item.notes
        task.recurrence = .once
        task.start = day
        task.projectID = projectID
        task.lifeProfileID = project.lifeProfileID
        var draft = self
        try draft.save(task, today: today)
        try draft.setListItem(itemID, done: true, in: projectID, at: now)
        self = draft
        return task
    }

    private mutating func changeList(_ projectID: UUID, _ change: (inout [ProjectListItem]) -> Void) throws {
        guard var all = projects, let index = all.firstIndex(where: { $0.id == projectID }) else { throw ProjectError.missing }
        var items = all[index].listItems ?? []
        change(&items)
        all[index].listItems = items.isEmpty ? nil : items
        projects = all
    }
}
