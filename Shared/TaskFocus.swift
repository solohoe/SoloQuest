import Foundation

struct TaskFocusContext: Codable, Equatable {
    let taskID: UUID
    let title: String
    let occurrence: QuestDay?
    let projectID: UUID?
    let lifeProfileID: UUID?
    let privateOnSystemSurfaces: Bool
}

extension Profile {
    func taskFocusPlan(for id: UUID, mode: StudyMode, minutes: Int, at now: Date = .now) throws -> StudyPlan {
        guard let task = questBook.quests.first(where: { $0.id == id }) else { throw QuestError.missing }
        let day = QuestDay(now)
        let project = questBook.project(for: task)
        var plan = StudyPlan()
        plan.mode = mode
        plan.minutes = minutes
        plan.weights = task.skillWeights ?? [:]
        plan.quests = task.measure == .duration ? [id] : []
        plan.bossID = project?.bossID
        plan.taskFocus = TaskFocusContext(taskID: id, title: task.title,
                                          occurrence: task.period == .daily && task.isScheduled(on: day) ? day : nil,
                                          projectID: project?.id, lifeProfileID: task.lifeProfileID ?? project?.lifeProfileID,
                                          privateOnSystemSurfaces: project?.privateOnSystemSurfaces ?? false)
        return plan
    }

    mutating func completeFocusedTask(_ id: UUID, on fallback: QuestDay, at now: Date = .now) throws {
        var draft = self
        let context = draft.study.active?.plan.taskFocus
        if draft.study.active != nil {
            guard context?.taskID == id else { throw StudyError.active }
            draft.study.act(.stop, at: now)
        }
        draft.questBook.syncStudy(draft.study.sessions, now: now)
        guard let task = draft.questBook.quests.first(where: { $0.id == id }) else { throw QuestError.missing }
        let date = task.creditDay(from: context?.occurrence ?? fallback)
        try draft.questBook.setStatus(.complete, for: id, at: now, dayOverride: date)
        draft.reconcileGame(now: now)
        self = draft
    }
}

extension StudySession {
    func linksTask(_ id: UUID) -> Bool { taskFocus?.taskID == id || quests.contains(id) }

    var label: String {
        if let taskFocus { return taskFocus.title }
        return manual ? "Manual study" : "Study session"
    }
}
