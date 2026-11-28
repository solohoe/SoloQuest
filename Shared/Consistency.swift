import Foundation

// MARK: Exams

struct StudyExam: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var date: QuestDay
    var targetHours = 20
    /// Only sessions for this subject count. Nil counts all study.
    var subjectID: UUID?
    var created = Date.now
    var taken = false
}

enum ExamPace: Equatable {
    case ahead, onTrack, behind, reached, past

    var title: String {
        switch self {
        case .ahead: "Ahead"
        case .onTrack: "On track"
        case .behind: "Behind"
        case .reached: "Goal reached"
        case .past: "Exam passed"
        }
    }
}

struct ExamProgress: Equatable {
    var exam: StudyExam
    var studiedMinutes: Int
    var targetMinutes: Int
    var daysLeft: Int
    /// Minutes per day needed from today to reach the target by the day before the exam.
    var minutesPerDay: Int
    var pace: ExamPace
}

enum ExamError: LocalizedError {
    case name, hours, date
    var errorDescription: String? {
        switch self {
        case .name: "Enter the exam or certification name."
        case .hours: "Choose between 1 and 1,000 study hours."
        case .date: "Choose an exam date from today onward."
        }
    }
}

extension StudyBook {
    var examList: [StudyExam] { exams ?? [] }

    /// Counts study sessions since the exam was added, then compares them with an even pace to the exam date.
    func progress(for exam: StudyExam, now: Date = .now, calendar: Calendar = QuestDay.calendar) -> ExamProgress {
        let today = QuestDay(now, calendar: calendar)
        let created = QuestDay(exam.created, calendar: calendar)
        let studied = sessions.filter { session in
            session.taskFocus == nil && session.ended >= exam.created &&
                (exam.subjectID == nil || session.subjectID == exam.subjectID)
        }.reduce(0) { $0 + $1.seconds } / 60
        let target = exam.targetHours * 60
        let daysLeft = today.distance(to: exam.date, calendar: calendar) ?? 0
        let remaining = max(0, target - studied)
        let perDay = remaining == 0 ? 0 : (remaining + max(1, daysLeft) - 1) / max(1, daysLeft)
        let pace: ExamPace
        if daysLeft < 0 || exam.taken {
            pace = .past
        } else if studied >= target {
            pace = .reached
        } else {
            let span = max(1, created.distance(to: exam.date, calendar: calendar) ?? 1)
            let elapsed = min(span, max(0, created.distance(to: today, calendar: calendar) ?? 0))
            let expected = target * elapsed / span
            let margin = max(30, target / 20)
            pace = studied >= expected + margin ? .ahead : studied + margin < expected ? .behind : .onTrack
        }
        return ExamProgress(exam: exam, studiedMinutes: studied, targetMinutes: target, daysLeft: daysLeft,
                            minutesPerDay: perDay, pace: pace)
    }

    /// The nearest exam that hasn't happened yet.
    func nextExam(now: Date = .now, calendar: Calendar = QuestDay.calendar) -> StudyExam? {
        let today = QuestDay(now, calendar: calendar)
        return examList.filter { !$0.taken && $0.date >= today }.min { $0.date < $1.date }
    }

    mutating func saveExam(_ input: StudyExam, today: QuestDay = QuestDay()) throws {
        var exam = input
        exam.name = exam.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !exam.name.isEmpty, exam.name.count <= 80 else { throw ExamError.name }
        guard (1...1_000).contains(exam.targetHours) else { throw ExamError.hours }
        if let subject = exam.subjectID, !subjects.contains(where: { $0.id == subject }) { exam.subjectID = nil }
        var list = examList
        if let index = list.firstIndex(where: { $0.id == exam.id }) {
            exam.created = list[index].created
            list[index] = exam
        } else {
            guard exam.date >= today else { throw ExamError.date }
            list.append(exam)
        }
        exams = list
    }

    mutating func removeExam(_ id: UUID) {
        exams = examList.filter { $0.id != id }
    }
}

// MARK: Weekly planning

extension QuestBook {
    static func weekStart(of day: QuestDay, calendar: Calendar = QuestDay.calendar) -> QuestDay {
        guard let date = day.date(in: calendar), let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else {
            return day
        }
        return QuestDay(start, calendar: calendar)
    }

    func needsWeeklyPlan(today: QuestDay, calendar: Calendar = QuestDay.calendar) -> Bool {
        plannedWeek != Self.weekStart(of: today, calendar: calendar)
    }

    mutating func markWeekPlanned(today: QuestDay, calendar: Calendar = QuestDay.calendar) {
        plannedWeek = Self.weekStart(of: today, calendar: calendar)
    }

    /// Weekly goals whose week ended before this one and that are still open.
    func unfinishedWeeklyGoals(today: QuestDay, calendar: Calendar = QuestDay.calendar) -> [Quest] {
        let start = Self.weekStart(of: today, calendar: calendar)
        return quests.filter { goal in
            goal.period == .weekly && !goal.paused && (goal.deadline.map { $0 < start } ?? false) &&
                (record(for: goal, on: today)?.status ?? .open) == .open && matchesLifeProfile(goal.lifeProfileID)
        }
    }

    /// Moves an unfinished goal's deadline to the end of the current week, keeping its progress.
    mutating func carryGoalToThisWeek(_ id: UUID, today: QuestDay, calendar: Calendar = QuestDay.calendar) throws {
        guard var goal = quests.first(where: { $0.id == id }), goal.period != .daily else { throw QuestError.missing }
        goal.deadline = QuestPeriod.weekly.defaultDeadline(from: today.date(in: calendar) ?? .now, calendar: calendar)
        try save(goal, today: today)
    }

    /// Drops an unfinished goal by marking it skipped, which keeps it in history.
    mutating func dropGoal(_ id: UUID, at now: Date = .now, calendar: Calendar = QuestDay.calendar) throws {
        try setStatus(.skipped, for: id, at: now, calendar: calendar)
    }
}

// MARK: Rest days

extension QuestBook {
    static let restDayLimit = 3
    static let completionsPerRestDay = 7

    private static func protectionKey(_ id: UUID, _ day: QuestDay) -> String { id.uuidString + "|" + day.widgetKey }

    /// One rest day for every seven completed habit occurrences, minus those already used, holding at most three.
    var restDaysAvailable: Int {
        let habits = Set(quests.filter { $0.period == .daily && $0.recurrence != .once }.map(\.id))
        let completed = records.filter { habits.contains($0.questID) && $0.status == .complete && $0.occurrence != nil }.count
        let used = protectedDays?.count ?? 0
        return min(Self.restDayLimit, max(0, completed / Self.completionsPerRestDay - used))
    }

    /// The most recent missed day in the last three days that follows at least one completion, if any.
    func protectableDay(for quest: Quest, today: QuestDay, calendar: Calendar = QuestDay.calendar) -> QuestDay? {
        guard quest.period == .daily, quest.recurrence != .once, let todayDate = today.date(in: calendar) else { return nil }
        for offset in 1...3 {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: todayDate) else { continue }
            let day = QuestDay(date, calendar: calendar)
            guard quest.isScheduled(on: day, calendar: calendar) else { continue }
            let status = record(for: quest, on: day)?.status ?? .open
            if status == .complete || status == .excused { continue }
            guard status == .open, let before = calendar.date(byAdding: .day, value: -1, to: date) else { return nil }
            return currentStreak(for: quest, through: QuestDay(before, calendar: calendar), calendar: calendar) > 0 ? day : nil
        }
        return nil
    }

    /// Uses a rest day to excuse a missed habit day so its streak continues.
    mutating func protectStreak(_ id: UUID, on day: QuestDay, at now: Date = .now, calendar: Calendar = QuestDay.calendar) throws {
        guard let quest = quests.first(where: { $0.id == id }), restDaysAvailable > 0,
              protectableDay(for: quest, today: QuestDay(now, calendar: calendar), calendar: calendar) == day else {
            throw QuestError.inactive
        }
        try setStatus(.excused, for: id, at: now, calendar: calendar, dayOverride: day)
        protectedDays = (protectedDays ?? []) + [Self.protectionKey(id, day)]
    }
}
