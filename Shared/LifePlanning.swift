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
    /// Minutes after midnight, from phrases such as “at 6pm”.
    var time: Int?
    var priority: ProjectPriority?
    /// A word after #, matched to a project name or kept as the category.
    var tag: String?

    private static let weekdayNames = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    /// Reads scheduling words anywhere in the text, for example
    /// “Gym at 6pm every Monday !high #fitness” or “Study networking for 60 minutes every Monday”.
    /// Words that aren't understood stay in the title.
    static func parse(_ original: String, at now: Date = .now, calendar: Calendar = QuestDay.calendar) -> Self {
        let source = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = QuestDay(now, calendar: calendar)
        var result = Self(title: source, start: today)
        let words = source.split(whereSeparator: \.isWhitespace).map(String.init)
        let lower = words.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ",.;")) }
        var kept: [String] = []
        var index = 0
        func word(_ offset: Int) -> String? { index + offset < lower.count ? lower[index + offset] : nil }

        while index < words.count {
            let current = lower[index]
            if current.hasPrefix("!"), let level = priority(current) {
                result.priority = level
                index += 1
            } else if current.hasPrefix("#"), current.count > 1 {
                result.tag = String(words[index].dropFirst()).trimmingCharacters(in: CharacterSet(charactersIn: ",.;"))
                index += 1
            } else if current == "today" {
                index += 1
            } else if current == "tomorrow", let date = calendar.date(byAdding: .day, value: 1, to: now) {
                result.start = QuestDay(date, calendar: calendar)
                index += 1
            } else if let repeating = repeatWord(current) {
                result.recurrence = repeating
                index += 1
            } else if current == "every", let next = word(1), let rule = everyRule(next) {
                result.recurrence = rule.recurrence
                result.weekday = rule.weekday
                index += 2
            } else if current == "on", let next = word(1), let weekday = weekdayNames.firstIndex(of: next) {
                result.start = upcoming(weekday + 1, from: now, calendar: calendar)
                index += 2
            } else if current == "at", let next = word(1), let parsed = clock(next, suffix: word(2), allowBare: true) {
                result.time = parsed.minutes
                index += 2 + parsed.consumed
            } else if let parsed = clock(current, suffix: word(1), allowBare: false) {
                result.time = parsed.minutes
                index += 1 + parsed.consumed
            } else if current == "for", let amount = word(1).flatMap({ Int($0) }), let unit = word(2),
                      let minutes = duration(amount, unit) {
                result.minutes = minutes
                index += 3
            } else if index == words.count - 1, let weekday = weekdayNames.firstIndex(of: current), kept.count > 0 {
                result.start = upcoming(weekday + 1, from: now, calendar: calendar)
                index += 1
            } else {
                kept.append(words[index])
                index += 1
            }
        }
        if result.recurrence == .weekdays && result.weekday == nil { result.recurrence = .workdays }
        if !kept.isEmpty { result.title = kept.joined(separator: " ") }
        return result
    }

    private static func priority(_ token: String) -> ProjectPriority? {
        switch token {
        case "!", "!!", "!high", "!h", "!important": .high
        case "!!!", "!urgent", "!critical": .critical
        case "!low", "!l": .low
        case "!medium", "!m": .medium
        default: nil
        }
    }

    private static func repeatWord(_ token: String) -> Recurrence? {
        switch token {
        case "daily": .everyDay
        case "weekdays": .workdays
        case "weekly": .weekly
        case "monthly": .monthly
        default: nil
        }
    }

    private static func everyRule(_ token: String) -> (recurrence: Recurrence, weekday: Int?)? {
        switch token {
        case "day": return (.everyDay, nil)
        case "weekday", "weekdays": return (.workdays, nil)
        case "week": return (.weekly, nil)
        case "month": return (.monthly, nil)
        case "weekend": return (.weekends, nil)
        default:
            guard let index = weekdayNames.firstIndex(of: token) else { return nil }
            return (.weekdays, index + 1)
        }
    }

    private static func duration(_ amount: Int, _ unit: String) -> Int? {
        let minutes: Int
        switch unit {
        case "minute", "minutes", "min", "mins": minutes = amount
        case "hour", "hours", "hr", "hrs": minutes = amount * 60
        default: return nil
        }
        return (1...1440).contains(minutes) ? minutes : nil
    }

    /// Understands 6pm, 6:30pm, 6 pm, 18:30 and noon. Bare hours such as “6” count only after “at”.
    private static func clock(_ token: String, suffix: String?, allowBare: Bool) -> (minutes: Int, consumed: Int)? {
        if token == "noon" { return (12 * 60, 0) }
        if token == "midnight" { return (0, 0) }
        var text = token
        var meridiem: String?
        var consumed = 0
        for marker in ["am", "pm", "a", "p"] where text.hasSuffix(marker) && text.count > marker.count {
            meridiem = String(marker.prefix(1))
            text.removeLast(marker.count)
            break
        }
        if meridiem == nil, let suffix, ["am", "pm"].contains(suffix) {
            meridiem = String(suffix.prefix(1))
            consumed = 1
        }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let hour = Int(parts[0]) else { return nil }
        let minute = parts.count == 2 ? Int(parts[1]) : 0
        guard let minute, (0..<60).contains(minute), parts.count == 1 || parts[1].count == 2 else { return nil }
        guard meridiem != nil || parts.count == 2 || allowBare else { return nil }
        var result = hour
        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            result = hour % 12 + (meridiem == "p" ? 12 : 0)
        } else {
            guard (0...23).contains(hour) else { return nil }
        }
        return (result * 60 + minute, consumed)
    }

    private static func upcoming(_ weekday: Int, from now: Date, calendar: Calendar) -> QuestDay {
        let current = calendar.component(.weekday, from: now)
        let offset = (weekday - current + 7) % 7
        return QuestDay(calendar.date(byAdding: .day, value: offset, to: now) ?? now, calendar: calendar)
    }

    func task(period: QuestPeriod, profile: UUID?, reminder: Bool = false, projects: [TaskProject] = []) -> Quest {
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
        if let priority {
            task.priorityLevel = priority
            task.priority = priority == .high || priority == .critical
        }
        if let tag {
            let key = tag.lowercased().filter { !$0.isWhitespace }
            if let project = projects.first(where: { $0.name.lowercased().filter { !$0.isWhitespace } == key && $0.status != .archived }) {
                task.projectID = project.id
                task.lifeProfileID = project.lifeProfileID ?? profile
            } else {
                task.category = tag
            }
        }
        if period == .daily, let time {
            task.time = time
            task.reminder = QuestReminder(hour: time / 60, minute: time % 60)
        } else if reminder {
            task.reminder = QuestReminder(hour: 9, minute: 0)
        }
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
