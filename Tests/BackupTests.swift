import Foundation
import XCTest
@testable import SoloQuest

final class BackupTests: XCTestCase {
    func testBackupRoundTripKeepsHistoryAndOmitsActiveTimer() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = ProfileStore(folder: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        let original = try store.update { profile in
            profile.characterName = "Rowan"
            var quest = Quest()
            quest.title = "Read"
            try profile.questBook.save(quest)
            try profile.questBook.setStatus(.complete, for: quest.id)
            profile.reconcileGame()
            try profile.study.start(StudyPlan(), at: .now)
        }
        let backup = try ProfileBackup.decode(ProfileBackup.encode(original))
        XCTAssertEqual(backup.profile.characterName, "Rowan")
        XCTAssertEqual(backup.profile.questBook, original.questBook)
        XCTAssertEqual(backup.profile.progression, original.progression)
        XCTAssertNil(backup.profile.study.active)
        XCTAssertNotNil(try store.read().study.active)

        try store.update { $0.characterName = "A different profile" }
        XCTAssertEqual(try store.replace(with: backup), backup.profile)
        XCTAssertEqual(try store.read(), backup.profile)
    }

    func testBadOrFutureBackupDoesNotAlterSavedProfile() throws {
        let store = ProfileStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let original = try store.update { $0.characterName = "Keep me" }
        let unrelated = Data(#"{"note":"not a backup"}"#.utf8)
        XCTAssertThrowsError(try ProfileBackup.decode(unrelated))
        let future = Data(#"{"format":"com.soloquest.backup","version":1,"profile":{"version":999}}"#.utf8)
        XCTAssertThrowsError(try ProfileBackup.decode(future)) { error in
            guard case BackupError.unsupportedProfile = error else { return XCTFail("Expected unsupported profile") }
        }

        var invalid = original
        let quest = Quest()
        invalid.questBook.quests = [quest, quest]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(invalid))) { error in
            guard case BackupError.invalidData = error else { return XCTFail("Expected invalid data") }
        }
        XCTAssertEqual(try store.read(), original)
    }

    func testLegacyBackupMigratesAndClearIsIdempotent() throws {
        let legacy = Data(#"{"format":"com.soloquest.backup","version":1,"exported":0,"profile":{"version":1,"characterName":"Legacy","onboardingComplete":true,"survivalEnabled":false,"smallWins":4}}"#.utf8)
        let upgraded = try ProfileBackup.decode(legacy)
        XCTAssertEqual(upgraded.profile.version, Profile.currentVersion)
        XCTAssertEqual(upgraded.profile.characterName, "Legacy")
        XCTAssertEqual(upgraded.profile.smallWins, 4)
        XCTAssertTrue(upgraded.profile.questBook.quests.isEmpty)

        let store = ProfileStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.folder) }
        _ = try store.replace(with: upgraded)
        XCTAssertEqual(try store.clear(), Profile())
        XCTAssertEqual(try store.clear(), Profile())
        XCTAssertEqual(try store.read(), Profile())
    }
}
