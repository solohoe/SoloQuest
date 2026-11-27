import Foundation

enum PlanningEnergy: String, Codable, CaseIterable, Identifiable {
    case low, steady, high
    var id: Self { self }
}

struct PriorityPreferences: Codable, Equatable {
    var availableMinutes = 60
    var energy: PlanningEnergy = .steady
    var favorDeadlines = true
}

enum TaskQuadrant: String, CaseIterable, Identifiable {
    case urgentImportant, important, urgent, neither
    var id: Self { self }
    var title: String {
        switch self {
        case .urgentImportant: "Urgent and important"
        case .important: "Important, not urgent"
        case .urgent: "Urgent, not important"
        case .neither: "Neither urgent nor important"
        }
    }
}

struct TaskRecommendation: Identifiable {
    let task: Quest
    let score: Int
    let reasons: [String]
    let quadrant: TaskQuadrant
    let blocked: Bool
    var id: UUID { task.id }
}

extension Quest {
    var planningPriority: ProjectPriority { priorityLevel ?? (priority ? .high : .medium) }
}

extension QuestBook {
    func recommendations(at now: Date = .now, calendar: Calendar = QuestDay.calendar) -> [TaskRecommendation] {
        let day = QuestDay(now, calendar: calendar)
        let settings = priorityPreferences ?? PriorityPreferences()
        let definitions = Dictionary(uniqueKeysWithValues: quests.map { ($0.id, $0) })
        let candidates = agenda(quests.filter {
            project(for: $0)?.status != .archived &&
            !$0.paused && $0.isScheduled(on: day, calendar: calendar) &&
                (record(for: $0, on: day)?.status ?? .open) == .open
        }, at: now, calendar: calendar)
        let pinned = Set(plan(for: day).priorities)
        return candidates.map { task in
            let project = project(for: task)
            let deadline = [task.deadline, task.parentID.flatMap { definitions[$0]?.deadline }, project?.deadline]
                .compactMap { $0 }.min()
            let days = deadline.flatMap { day.distance(to: $0, calendar: calendar) }
            let priority = task.planningPriority
            let urgent = task.urgentOverride ?? days.map { $0 <= 2 } ?? false
            let important = task.importantOverride ?? (priority == .high || priority == .critical || pinned.contains(task.id))
            let quadrant: TaskQuadrant = urgent ? (important ? .urgentImportant : .urgent) : (important ? .important : .neither)
            let blocked = !unmetPrerequisites(task, on: day, calendar: calendar).isEmpty
            var score = 0
            var reasons: [String] = []
            if pinned.contains(task.id) {
                score += 25
                reasons.append("Pinned for today")
            }
            if priority == .high || priority == .critical {
                score += priority == .critical ? 20 : 12
                reasons.append(priority == .critical ? "Critical priority" : "High priority")
            } else if priority == .low { score -= 5 }
            if task.importantOverride == true {
                score += 6
                reasons.append("Marked important")
            }
            if urgent {
                score += settings.favorDeadlines ? 12 : 4
                reasons.append(days.map { $0 < 0 } == true ? "Overdue" : "Urgent")
            } else if settings.favorDeadlines, let days, (0...7).contains(days) {
                score += 5
                reasons.append("Due this week")
            }
            if let project, project.pinned || project.priority == .high || project.priority == .critical {
                score += 6
                reasons.append("Priority project")
            }
            if let estimate = task.estimatedMinutes, estimate > 0 {
                if estimate <= settings.availableMinutes {
                    score += 8
                    reasons.append("Fits your available time")
                } else {
                    score -= 10
                    reasons.append("Over your time budget")
                }
                if settings.energy == .low && estimate <= 20 {
                    score += 6
                    reasons.append("Short task for a low-energy day")
                } else if settings.energy == .high && estimate >= 45 && estimate <= settings.availableMinutes {
                    score += 6
                    reasons.append("Longer task fits your energy choice")
                }
            }
            if blocked {
                score -= 100
                reasons.append("Waiting on prerequisites")
            }
            return TaskRecommendation(task: task, score: score, reasons: reasons, quadrant: quadrant, blocked: blocked)
        }.sorted {
            $0.score == $1.score ? $0.task.title.localizedStandardCompare($1.task.title) == .orderedAscending : $0.score > $1.score
        }
    }
}
