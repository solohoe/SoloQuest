import Foundation

enum BackupFrequency: String, CaseIterable, Identifiable {
    case daily, weekly, off
    var id: Self { self }
    var title: String {
        switch self {
        case .daily: "Every day"
        case .weekly: "Every week"
        case .off: "Off"
        }
    }
}

/// Writes dated backup files on a schedule and keeps only the newest few.
enum AutoBackup {
    static let prefix = "SoloQuest-backup-"
    static let keep = 5

    static func fileName(for date: Date, calendar: Calendar = QuestDay.calendar) -> String {
        let day = QuestDay(date, calendar: calendar)
        return prefix + String(format: "%04d-%02d-%02d", day.year, day.month, day.day) + ".json"
    }

    /// Daily backups run once per civil day. Weekly backups run after seven days.
    static func isDue(last: Date?, now: Date, frequency: BackupFrequency, calendar: Calendar = QuestDay.calendar) -> Bool {
        guard frequency != .off else { return false }
        guard let last else { return true }
        switch frequency {
        case .daily: return QuestDay(last, calendar: calendar) < QuestDay(now, calendar: calendar)
        case .weekly: return now.timeIntervalSince(last) >= 7 * 86_400
        case .off: return false
        }
    }

    /// Saves a validated backup into the folder, replacing today's file, then removes older backups beyond the limit.
    @discardableResult
    static func write(_ profile: Profile, to folder: URL, now: Date = .now, keep: Int = keep,
                      calendar: Calendar = QuestDay.calendar) throws -> URL {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try ProfileBackup.encode(profile, at: now)
        let url = folder.appending(path: fileName(for: now, calendar: calendar))
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        try prune(folder, keep: keep)
        return url
    }

    /// Removes only files this feature created, keeping the newest by their dated names.
    static func prune(_ folder: URL, keep: Int = keep) throws {
        let files = FileManager.default
        let backups = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in backups.dropFirst(max(1, keep)) { try files.removeItem(at: old) }
    }
}
