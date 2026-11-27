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
