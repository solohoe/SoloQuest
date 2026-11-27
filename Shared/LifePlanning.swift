import Foundation

struct LifeProfile: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var icon = "person.crop.circle"
    var color = "blue"
    var workdays: Set<Int> = [2, 3, 4, 5, 6]
    var opensAt = 9 * 60
    var closesAt = 17 * 60
    var hideOutsideHours = false
    var unfinishedPolicy: UnfinishedPolicy?
    var defaultRecurrence: Recurrence = .everyDay

    func showsTasks(at date: Date, calendar: Calendar = QuestDay.calendar) -> Bool {
        guard hideOutsideHours else { return true }
        let value = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        return workdays.contains(calendar.component(.weekday, from: date)) && value >= opensAt && value < closesAt
    }
}

struct CaptureItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var text: String
    var created: Date
    var lifeProfileID: UUID?
    var note = false
}

struct LifeWorkspace: Codable, Equatable {
    var profiles: [LifeProfile] = []
    var activeProfileID: UUID?
    var captures: [CaptureItem] = []
}

enum LifePlanningError: LocalizedError {
    case profile, capture, unavailable
    var errorDescription: String? {
        switch self {
        case .profile: "Enter a profile name and valid work hours."
        case .capture: "Enter a task, idea or reminder."
        case .unavailable: "This inbox item is no longer available."
        }
    }
}

struct CaptureSuggestion {
    var title: String
    var start: QuestDay
    var recurrence: Recurrence = .once
    var weekday: Int?
    var minutes: Int?

    static func parse(_ original: String, at now: Date = .now, calendar: Calendar = QuestDay.calendar) -> Self {
        let source = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = QuestDay(now, calendar: calendar)
        var result = Self(title: source, start: today)
        var words = source.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.count >= 2 {
            let last = words[words.count - 1].lowercased()
            let before = words[words.count - 2].lowercased()
            if last == "today" || last == "tomorrow" {
                if last == "tomorrow", let date = calendar.date(byAdding: .day, value: 1, to: now) {
                    result.start = QuestDay(date, calendar: calendar)
                }
                words.removeLast()
            } else if words.count >= 3 && before == "every" {
                if last == "day" { result.recurrence = .everyDay }
                else if last == "weekday" { result.recurrence = .workdays }
                else if let index = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
                    .firstIndex(of: last) {
                    result.recurrence = .weekdays
                    result.weekday = index + 1
                }
                if result.recurrence != .once { words.removeLast(2) }
            }
        }
        if words.count >= 4 {
            let end = words.count
            if words[end - 3].lowercased() == "for", let minutes = Int(words[end - 2]),
               (1...1440).contains(minutes), ["minute", "minutes", "min"].contains(words[end - 1].lowercased()) {
                result.minutes = minutes
                words.removeLast(3)
            }
        }
        if !words.isEmpty { result.title = words.joined(separator: " ") }
        return result
    }

    func task(period: QuestPeriod, profile: UUID?, reminder: Bool = false) -> Quest {
        var task = Quest()
        task.title = title
        task.lifeProfileID = profile
        task.period = period
        task.start = start
        task.recurrence = recurrence
        if let weekday { task.weekdays = [weekday] }
        if let minutes {
            task.measure = .duration
            task.target = Decimal(minutes)
            task.unit = "minutes"
        }
        if reminder { task.reminder = QuestReminder(hour: 9, minute: 0) }
        if period != .daily { task.deadline = start }
        return task
    }
}

extension QuestBook {
    var lifeWorkspace: LifeWorkspace { workspace ?? LifeWorkspace() }
    var activeLifeProfile: LifeProfile? {
        lifeWorkspace.profiles.first { $0.id == lifeWorkspace.activeProfileID }
    }

    func matchesLifeProfile(_ id: UUID?) -> Bool {
        activeLifeProfile.map { $0.id == id } ?? true
    }

    func agenda(_ quests: [Quest], at date: Date, showHidden: Bool = false, selectedOnly: Bool = true,
                calendar: Calendar = QuestDay.calendar) -> [Quest] {
        let profiles = Dictionary(uniqueKeysWithValues: lifeWorkspace.profiles.map { ($0.id, $0) })
        let selected = activeLifeProfile?.id
        return quests.filter { quest in
            guard !selectedOnly || selected == nil || selected == quest.lifeProfileID else { return false }
            guard !showHidden, let id = quest.lifeProfileID, let profile = profiles[id] else { return true }
            return profile.showsTasks(at: date, calendar: calendar)
        }
    }

    mutating func saveLifeProfile(_ input: LifeProfile) throws {
        var profile = input
        profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !profile.name.isEmpty, (0..<1440).contains(profile.opensAt),
              (1...1440).contains(profile.closesAt), profile.opensAt < profile.closesAt,
              profile.workdays.allSatisfy({ (1...7).contains($0) }), !profile.workdays.isEmpty else {
            throw LifePlanningError.profile
        }
        var workspace = lifeWorkspace
        if let index = workspace.profiles.firstIndex(where: { $0.id == profile.id }) { workspace.profiles[index] = profile }
        else { workspace.profiles.append(profile) }
        self.workspace = workspace
    }

    mutating func selectLifeProfile(_ id: UUID?) {
        var workspace = lifeWorkspace
        workspace.activeProfileID = workspace.profiles.contains(where: { $0.id == id }) ? id : nil
        self.workspace = workspace
    }

    mutating func capture(_ input: String, at now: Date = .now) throws {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw LifePlanningError.capture }
        var workspace = lifeWorkspace
        workspace.captures.append(CaptureItem(text: String(text.prefix(1_000)), created: now,
                                              lifeProfileID: workspace.activeProfileID))
        self.workspace = workspace
    }

    mutating func convertCapture(_ id: UUID, to quest: Quest, today: QuestDay = QuestDay()) throws {
        guard lifeWorkspace.captures.contains(where: { $0.id == id && !$0.note }) else { throw LifePlanningError.unavailable }
        try save(quest, today: today)
        removeCapture(id)
    }

    mutating func convertCaptureToTemplate(_ id: UUID, task: Quest) throws {
        guard lifeWorkspace.captures.contains(where: { $0.id == id && !$0.note }) else { throw LifePlanningError.unavailable }
        _ = saveTemplate(from: task)
        removeCapture(id)
    }

    mutating func keepCaptureAsNote(_ id: UUID) {
        var workspace = lifeWorkspace
        if let index = workspace.captures.firstIndex(where: { $0.id == id }) { workspace.captures[index].note = true }
        self.workspace = workspace
    }

    mutating func removeCapture(_ id: UUID) {
        var workspace = lifeWorkspace
        workspace.captures.removeAll { $0.id == id }
        self.workspace = workspace
    }
}
