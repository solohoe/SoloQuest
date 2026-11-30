import Foundation

enum TaskDeletionError: LocalizedError, Equatable {
    case missing
    case bossGoal(String)
    case rewardGoal(String)

    var errorDescription: String? {
        switch self {
        case .missing: "This task no longer exists."
        case .bossGoal(let boss): "This goal is the target of the boss battle \(boss). Change or finish that battle first."
        case .rewardGoal(let reward): "This goal unlocks the real-life reward \(reward). Change that reward first."
        }
    }
}

extension QuestBook {
    /// Live tasks plus deleted ones. Rewards, dungeons and backups use this, so deleting a task never takes back
    /// XP, gold or history earned from it.
    var everyTask: [Quest] { quests + (deletedTasks ?? []) }

    /// Removes a task from every list and schedule. Its history and records stay, so past rewards are kept.
    mutating func deleteTask(_ id: UUID, today: QuestDay = QuestDay()) throws {
        guard let index = quests.firstIndex(where: { $0.id == id }) else { throw TaskDeletionError.missing }
        var task = quests.remove(at: index)

        // End the schedule from today, so the task no longer counts toward perfect days or streaks.
        task.paused = true
        task.scheduleHistory.removeAll { $0.effective >= today }
        task.scheduleHistory.append(task.revision(effective: today))
        task.scheduleHistory.sort { $0.effective < $1.effective }
        deletedTasks = (deletedTasks ?? []) + [task]

        for other in quests.indices {
            if quests[other].parentID == id { quests[other].parentID = nil }
            if quests[other].prerequisiteIDs?.remove(id) != nil, quests[other].prerequisiteIDs?.isEmpty == true {
                quests[other].prerequisiteIDs = nil
            }
        }
        if var blocks = calendarBlocks {
            for block in blocks.indices where blocks[block].taskID == id { blocks[block].taskID = nil }
            calendarBlocks = blocks
        }
        if var plans = dailyPlans {
            for plan in plans.indices where plans[plan].day >= today { plans[plan].priorities.removeAll { $0 == id } }
            dailyPlans = plans
        }
    }
}

extension Profile {
    /// Deletes a task after checking nothing still running depends on it.
    mutating func deleteTask(_ id: UUID, now: Date = .now) throws {
        let today = QuestDay(now)
        guard let task = questBook.quests.first(where: { $0.id == id }) else { throw TaskDeletionError.missing }
        for boss in game.bosses where boss.goal == id {
            let finished = game.progress(boss, quests: questBook, study: study).won || (boss.deadline.map { $0 < today } ?? false)
            if !finished { throw TaskDeletionError.bossGoal(boss.name) }
        }
        if let reward = realRewards.rewards.first(where: { !$0.archived && $0.requirement == .goal && $0.goalID == task.id }) {
            throw TaskDeletionError.rewardGoal(reward.title)
        }
        try questBook.deleteTask(id, today: today)
        for skill in progression.skills.indices {
            guard var roadmap = progression.skills[skill].roadmap else { continue }
            for step in roadmap.indices { roadmap[step].questIDs.remove(id) }
            progression.skills[skill].roadmap = roadmap
        }
    }
}
