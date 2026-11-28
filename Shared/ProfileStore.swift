import Darwin
import Foundation

struct Profile: Codable, Equatable {
    static let currentVersion = 31
    let version: Int
    var characterName: String
    var onboardingComplete: Bool
    var survivalEnabled: Bool
    var smallWins: Int
    var focusEnd: Date?
    var questBook: QuestBook
    var progression: Progression
    var study: StudyBook
    var game: Gameplay
    var notificationSettings: NotificationPreferences?
    var notificationPreferences: NotificationPreferences { notificationSettings ?? NotificationPreferences() }

    private enum CodingKeys: String, CodingKey {
        case version, characterName, onboardingComplete, survivalEnabled, smallWins, focusEnd, questBook, progression, study, game, notificationSettings
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let storedVersion = try fields.decode(Int.self, forKey: .version)
        version = Self.currentVersion
        characterName = try fields.decode(String.self, forKey: .characterName)
        onboardingComplete = try fields.decode(Bool.self, forKey: .onboardingComplete)
        survivalEnabled = try fields.decode(Bool.self, forKey: .survivalEnabled)
        smallWins = try fields.decode(Int.self, forKey: .smallWins)
        focusEnd = try fields.decodeIfPresent(Date.self, forKey: .focusEnd)
        questBook = storedVersion == 1 ? QuestBook() : try fields.decode(QuestBook.self, forKey: .questBook)
        progression = storedVersion < 3 ? Progression() : try fields.decode(Progression.self, forKey: .progression)
        study = storedVersion < 4 ? StudyBook() : try fields.decode(StudyBook.self, forKey: .study)
        game = storedVersion < 5 ? Gameplay() : try fields.decode(Gameplay.self, forKey: .game)
        notificationSettings = try fields.decodeIfPresent(NotificationPreferences.self, forKey: .notificationSettings)
    }

    init() {
        version = Self.currentVersion
        characterName = ""
        onboardingComplete = false
        survivalEnabled = false
        smallWins = 0
        focusEnd = nil
        questBook = QuestBook()
        progression = Progression()
        study = StudyBook()
        game = Gameplay()
    }

    var displayName: String { characterName.isEmpty ? "Adventurer" : characterName }

    func activeFocus(at date: Date = .now) -> Date? {
        focusEnd.flatMap { $0 > date ? $0 : nil }
    }
}

enum StoreError: Error {
    case groupUnavailable
    case unsupportedVersion(Int)
    case fileLock(Int32)
    case tallyLimit
}

struct ProfileStore: Sendable {
    static let defaultGroupID = "group.com.solohoe.soloquest"
    /// Sideloading tools such as AltStore register the group under the signer's team and record the
    /// final identifier in ALTAppGroups, so the app and widgets read it from their Info.plist.
    static let groupID = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String])?.first ?? defaultGroupID

    let folder: URL

    static func shared() throws -> Self {
        guard let folder = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupID
        ) else { throw StoreError.groupUnavailable }
        return Self(folder: folder.appending(path: "SoloQuest", directoryHint: .isDirectory))
    }

    /// Moves a profile saved in the app's own storage into this store when this store is still empty,
    /// so turning on shared storage never hides earlier data. The old file is kept as a renamed copy.
    @discardableResult
    func adopt(from other: URL) throws -> Bool {
        try withLock(exclusive: true) {
            let files = FileManager.default
            let source = other.appending(path: "profile.json")
            guard !files.fileExists(atPath: dataURL.path(percentEncoded: false)), files.fileExists(atPath: source.path(percentEncoded: false)) else { return false }
            try files.copyItem(at: source, to: dataURL)
            let moved = other.appending(path: "profile-moved-to-shared.json")
            try? files.removeItem(at: moved)
            try files.moveItem(at: source, to: moved)
            return true
        }
    }

    func read() throws -> Profile {
        try withLock(exclusive: false) { try load() }
    }

    @discardableResult
    func update(_ change: (inout Profile) throws -> Void) throws -> Profile {
        try withLock(exclusive: true) {
            var profile = try load()
            try change(&profile)
            try persist(profile)
            return profile
        }
    }

    func replace(with backup: ProfileBackup) throws -> Profile {
        try withLock(exclusive: true) {
            try persist(backup.profile)
            return backup.profile
        }
    }

    func clear() throws -> Profile {
        try withLock(exclusive: true) {
            do {
                try FileManager.default.removeItem(at: dataURL)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                return Profile()
            }
            return Profile()
        }
    }

    private func persist(_ profile: Profile) throws {
        let data = try JSONEncoder().encode(profile)
        try data.write(to: dataURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func recordWin() throws -> Profile {
        try update { profile in
            guard profile.smallWins < Int.max else { throw StoreError.tallyLimit }
            profile.smallWins += 1
        }
    }

    private var dataURL: URL { folder.appending(path: "profile.json") }

    private func load() throws -> Profile {
        struct Header: Decodable { let version: Int }
        let data: Data
        do {
            data = try Data(contentsOf: dataURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Profile()
        }
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard (1...Profile.currentVersion).contains(header.version) else { throw StoreError.unsupportedVersion(header.version) }
        return try JSONDecoder().decode(Profile.self, from: data)
    }

    private func withLock<T>(exclusive: Bool, _ operation: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let descriptor = folder.appending(path: "profile.lock").withUnsafeFileSystemRepresentation {
            path in path.map { Darwin.open($0, O_CREAT | O_RDWR, mode_t(0o600)) } ?? -1
        }
        guard descriptor >= 0 else { throw StoreError.fileLock(errno) }
        defer { Darwin.close(descriptor) }

        while flock(descriptor, exclusive ? LOCK_EX : LOCK_SH) != 0 {
            let code = errno
            if code != EINTR { throw StoreError.fileLock(code) }
        }
        defer { flock(descriptor, LOCK_UN) }
        return try operation()
    }
}
