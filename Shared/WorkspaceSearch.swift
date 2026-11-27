import Foundation

enum SearchKind: String, Codable, CaseIterable, Identifiable {
    case all, tasks, projects, routines, inbox, skills
    var id: Self { self }
}

enum SearchTaskStatus: String, Codable, CaseIterable, Identifiable {
    case any, scheduledToday, open, complete, blocked, overdue
    var id: Self { self }

    var title: String { self == .scheduledToday ? "Scheduled today" : rawValue.capitalized }
}

struct WorkspaceQuery: Codable, Equatable {
    var text = ""
    var kind: SearchKind = .all
    var status: SearchTaskStatus = .any
    var category = ""
    var lifeProfileID: UUID?
}

struct SearchPreset: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var query: WorkspaceQuery
}

struct WorkspaceMatches {
    var tasks: [Quest] = []
    var projects: [TaskProject] = []
    var routines: [TaskRoutine] = []
    var captures: [CaptureItem] = []
    var skills: [Skill] = []

    var count: Int { tasks.count + projects.count + routines.count + captures.count + skills.count }
}

extension Profile {
    func find(_ query: WorkspaceQuery, at now: Date = .now) -> WorkspaceMatches {
        let book = questBook
        let day = QuestDay(now)
        let words = query.text.split(whereSeparator: \.isWhitespace).map(String.init)
        func matches(_ fields: [String], scope: UUID?) -> Bool {
            guard query.lifeProfileID == nil || query.lifeProfileID == scope else { return false }
            return words.allSatisfy { word in fields.contains { $0.localizedStandardContains(word) } }
        }
        var result = WorkspaceMatches()
        if query.kind == .all || query.kind == .tasks {
            result.tasks = book.quests.filter { task in
                guard matches([task.title, task.details, task.notes, task.category] + task.subtasks.map(\.title),
                              scope: task.lifeProfileID),
                      query.category.isEmpty || task.category.localizedStandardContains(query.category) else { return false }
                let state = book.record(for: task, on: day)?.status ?? .open
                switch query.status {
                case .any: return true
                case .scheduledToday: return task.period == .daily && task.isScheduled(on: day)
                case .open: return state == .open
                case .complete: return book.projectTaskComplete(task, on: day)
                case .blocked: return state == .open && !book.unmetPrerequisites(task, on: day).isEmpty
                case .overdue:
                    return task.period != .daily && (task.deadline.map { $0 < day } ?? false) && state != .complete
                }
            }
        }
        guard query.status == .any && query.category.isEmpty else { return result }
        if query.kind == .all || query.kind == .projects {
            result.projects = book.allProjects.filter { matches([$0.name, $0.details, $0.notes], scope: $0.lifeProfileID) }
        }
        if query.kind == .all || query.kind == .routines {
            result.routines = book.planningLibrary.routines.filter { matches([$0.title, $0.notes], scope: $0.lifeProfileID) }
        }
        if query.kind == .all || query.kind == .inbox {
            result.captures = book.lifeWorkspace.captures.filter { matches([$0.text], scope: $0.lifeProfileID) }
        }
        if query.kind == .all || query.kind == .skills {
            result.skills = progression.skills.filter { matches([$0.name], scope: $0.lifeProfileID) }
        }
        return result
    }
}

extension QuestBook {
    mutating func saveSearch(title: String, query: WorkspaceQuery) -> Bool {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !title.isEmpty else { return false }
        var presets = searchPresets ?? []
        if let index = presets.firstIndex(where: { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) {
            presets[index].query = query
        } else {
            presets.append(SearchPreset(title: title, query: query))
        }
        searchPresets = presets
        return true
    }

    mutating func removeSearch(_ id: UUID) {
        searchPresets?.removeAll { $0.id == id }
    }
}
