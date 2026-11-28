import Foundation
import XCTest
@testable import SoloQuest

/// Saves a populated profile the way schema 18 stored it, then loads it with the current app.
final class UpgradeCompatibilityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func populatedProfile() throws -> Profile {
        var profile = Profile()
        profile.characterName = "Rowan"
        profile.onboardingComplete = true
        let day = QuestDay(now)
        let tasks = ["Read", "Walk", "Write"].map { Quest(title: $0, start: day) }
        for task in tasks { try profile.questBook.save(task, today: day) }
        var goal = Quest(title: "Finish the course", start: day)
        goal.period = .monthly
        goal.deadline = day
        try profile.questBook.save(goal, today: day)
        for task in tasks.prefix(2) { try profile.questBook.setStatus(.complete, for: task.id, at: now) }
        try profile.progression.saveSkill(Skill(name: "Programming"))
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(1_800))
        profile.game.appearance.hair = "red"
        profile.enterDungeon(.daily, now: now)
        profile.reconcileGame(now: now.addingTimeInterval(1_800))
        return profile
    }

    func testSchema18ProfileLoadsWithTheSameProgress() throws {
        let original = try populatedProfile()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        json["version"] = 18
        var game = try XCTUnwrap(json["game"] as? [String: Any])
        for key in ["realRewards", "recordsSeen", "world", "companionLog", "home", "collectionLog", "prestige", "seasonSettings"] {
            game.removeValue(forKey: key)
        }
        var appearance = try XCTUnwrap(game["appearance"] as? [String: Any])
        appearance.removeValue(forKey: "beard")
        game["appearance"] = appearance
        json["game"] = game
        var book = try XCTUnwrap(json["questBook"] as? [String: Any])
        book.removeValue(forKey: "externalSync")
        json["questBook"] = book

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: json).write(to: folder.appending(path: "profile.json"))
        let store = ProfileStore(folder: folder)
        var loaded = try store.read()

        XCTAssertEqual(loaded.version, Profile.currentVersion)
        XCTAssertEqual(loaded.characterName, "Rowan")
        XCTAssertEqual(loaded.questBook.quests.map(\.title), original.questBook.quests.map(\.title))
        XCTAssertEqual(loaded.questBook.records.count, original.questBook.records.count)
        XCTAssertEqual(loaded.study.sessions, original.study.sessions)
        XCTAssertEqual(loaded.game.appearance.hair, "red")
        XCTAssertNil(loaded.game.appearance.beard)
        XCTAssertEqual(loaded.game.dungeonRuns, original.game.dungeonRuns)

        loaded.reconcileGame(now: now.addingTimeInterval(1_800))
        XCTAssertEqual(loaded.progression.xp, original.progression.xp)
        XCTAssertEqual(loaded.progression.gold, original.progression.gold)
        XCTAssertEqual(loaded.availableGold, original.availableGold)
        XCTAssertEqual(Set(loaded.progression.ledger.filter(\.active).map(\.id)),
                       Set(original.progression.ledger.filter(\.active).map(\.id)))
        XCTAssertEqual(loaded.game.unlocked.keys.sorted(), original.game.unlocked.keys.sorted())
        XCTAssertEqual(loaded.personalRecords().map(\.value), original.personalRecords().map(\.value))

        let saved = try store.update { _ in }
        XCTAssertEqual(saved.version, Profile.currentVersion)
        let backup = try ProfileBackup.decode(ProfileBackup.encode(saved))
        XCTAssertEqual(backup.profile.questBook.quests.count, original.questBook.quests.count)
    }
}
