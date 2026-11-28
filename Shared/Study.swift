import Foundation

enum StudyMode: String, Codable, CaseIterable, Identifiable {
    case countdown, stopwatch, pomodoro
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum StudyPhase: String, Codable {
    case focus, shortBreak, longBreak
    var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        }
    }
}

struct StudySubject: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var weeklyMinutes = 0
    var monthlyMinutes = 0
}

struct StudySettings: Codable, Equatable {
    var weeklyMinutes = 0
    var monthlyMinutes = 0
    var xpPerMinute = 2
    var goldInterval = 2
    var notifications = false
}

struct StudyPlan: Codable, Equatable {
    var mode: StudyMode = .countdown
    var minutes = 25
    var shortBreak = 5
    var longBreak = 15
    var cycle = 4
    var taskFocus: TaskFocusContext?
    var subjectID: UUID?
    var weights: [UUID: Int] = [:]
    var quests: Set<UUID> = []
    var bossID: UUID?
    var notes = ""

    func limit(for phase: StudyPhase) -> TimeInterval? {
        switch phase {
        case .focus: mode == .stopwatch ? nil : Double(minutes * 60)
        case .shortBreak: Double(shortBreak * 60)
        case .longBreak: Double(longBreak * 60)
        }
    }
}

struct StudyTimer: Codable, Equatable, Identifiable {
    var id = UUID()
    var plan: StudyPlan
    var phase: StudyPhase = .focus
    var completedFocus = 0
    var started: Date
    var runningSince: Date?
    var accumulated: TimeInterval = 0
    var waiting = false

    func elapsed(at date: Date) -> TimeInterval {
        let total = accumulated + (runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0)
        return plan.limit(for: phase).map { min(total, $0) } ?? total
    }

    var deadline: Date? {
        guard let runningSince else { return nil }
        guard let limit = plan.limit(for: phase) else { return nil }
        return runningSince.addingTimeInterval(max(0, limit - accumulated))
    }

    var isPaused: Bool { runningSince == nil && !waiting }
}

struct StudySession: Codable, Equatable, Identifiable {
    var id = UUID()
    var mode: StudyMode?
    var ended: Date
    var day: QuestDay
    var seconds: Int
    var taskFocus: TaskFocusContext?
    var subjectID: UUID?
    var weights: [UUID: Int]
    var quests: Set<UUID>
    var bossID: UUID?
    var notes: String
    var xpPerMinute: Int
    var goldInterval: Int

    var manual: Bool { mode == nil }
    var minutes: Int { seconds / 60 }
    var reward: Reward { Reward(xp: minutes * xpPerMinute, gold: minutes / max(1, goldInterval)) }
}

enum StudyAction {
    case pause, resume, stop, cancel, restart, advance, skipBreak
}

enum StudyError: LocalizedError {
    case active, plan, invalidSession, invalidSubject
    var errorDescription: String? {
        switch self {
        case .active: "Finish or cancel the current session first."
        case .plan: "Check the durations and make skill percentages add up to 100%."
        case .invalidSession: "Enter a duration between 1 minute and 24 hours and a date in the past."
        case .invalidSubject: "Enter a subject name."
        }
    }
}

struct StudyBook: Codable, Equatable {
    var active: StudyTimer?
    var subjects: [StudySubject] = []
    var sessions: [StudySession] = []
    var settings = StudySettings()
    var exams: [StudyExam]?

    mutating func start(_ plan: StudyPlan, at now: Date) throws {
        guard active == nil else { throw StudyError.active }
        try validate(plan)
        active = StudyTimer(plan: plan, started: now, runningSince: now)
    }

    mutating func settle(at now: Date, calendar: Calendar = QuestDay.calendar) {
        guard let timer = active, let deadline = timer.deadline, deadline <= now else { return }
        if timer.phase == .focus {
            save(timer, at: deadline, calendar: calendar)
            if timer.plan.mode != .pomodoro {
                active = nil
                return
            }
            let completed = timer.completedFocus + 1
            let phase: StudyPhase = completed.isMultiple(of: timer.plan.cycle) ? .longBreak : .shortBreak
            active = StudyTimer(plan: timer.plan, phase: phase, completedFocus: completed,
                                started: deadline, runningSince: nil, waiting: true)
        } else {
            active = StudyTimer(plan: timer.plan, completedFocus: timer.completedFocus,
                                started: deadline, runningSince: nil, waiting: true)
        }
    }

    mutating func act(_ action: StudyAction, at now: Date, calendar: Calendar = QuestDay.calendar) {
        let priorID = active?.id
        settle(at: now, calendar: calendar)
        guard var timer = active else { return }
        switch action {
        case .pause:
            guard timer.runningSince != nil else { return }
            timer.accumulated = timer.elapsed(at: now)
            timer.runningSince = nil
        case .resume, .advance:
            guard timer.runningSince == nil, priorID == timer.id else { return }
            timer.runningSince = now
            timer.waiting = false
        case .stop:
            if timer.phase == .focus && !timer.waiting { save(timer, at: now, calendar: calendar) }
            active = nil
            return
        case .cancel:
            active = nil
            return
        case .restart:
            timer = StudyTimer(plan: timer.plan, phase: timer.phase, completedFocus: timer.completedFocus,
                               started: now, runningSince: now)
        case .skipBreak:
            guard timer.phase != .focus else { return }
            timer = StudyTimer(plan: timer.plan, completedFocus: timer.completedFocus,
                               started: now, runningSince: nil, waiting: true)
        }
        active = timer
    }

    mutating func log(plan: StudyPlan, minutes: Int, ended: Date, now: Date = .now,
                      calendar: Calendar = QuestDay.calendar) throws {
        try validate(plan)
        guard (1...1440).contains(minutes), ended <= now else { throw StudyError.invalidSession }
        sessions.append(makeSession(id: UUID(), plan: plan, mode: nil, seconds: minutes * 60,
                                    ended: ended, calendar: calendar))
    }

    mutating func correct(_ id: UUID, notes: String, minutes: Int?) throws {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        if let minutes, sessions[index].manual {
            guard (1...1440).contains(minutes) else { throw StudyError.invalidSession }
            sessions[index].seconds = minutes * 60
        }
        sessions[index].notes = notes
    }

    private func validate(_ plan: StudyPlan) throws {
        let weights = plan.weights.values
        guard (1...1440).contains(plan.minutes), (1...180).contains(plan.shortBreak),
              (1...180).contains(plan.longBreak), (1...12).contains(plan.cycle),
              weights.isEmpty || (weights.allSatisfy { (1...100).contains($0) } && weights.reduce(0, +) == 100)
        else { throw StudyError.plan }
    }

    private mutating func save(_ timer: StudyTimer, at date: Date, calendar: Calendar) {
        let seconds = Int(timer.elapsed(at: date))
        guard seconds > 0, !sessions.contains(where: { $0.id == timer.id }) else { return }
        sessions.append(makeSession(id: timer.id, plan: timer.plan, mode: timer.plan.mode,
                                    seconds: seconds, ended: date, calendar: calendar))
    }

    private func makeSession(id: UUID, plan: StudyPlan, mode: StudyMode?, seconds: Int,
                             ended: Date, calendar: Calendar) -> StudySession {
        StudySession(id: id, mode: mode, ended: ended, day: QuestDay(ended, calendar: calendar),
                     seconds: seconds, taskFocus: plan.taskFocus, subjectID: plan.subjectID, weights: plan.weights, quests: plan.quests, bossID: plan.bossID,
                     notes: plan.notes, xpPerMinute: settings.xpPerMinute, goldInterval: settings.goldInterval)
    }
}

struct StudyQuestCredit: Codable, Equatable {
    var questID: UUID
    var occurrence: QuestDay?
    var day: QuestDay
    var ended: Date
    var seconds: Int
}
