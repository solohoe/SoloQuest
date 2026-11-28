import Foundation
import XCTest
@testable import SoloQuest

final class WeeklyGoalsAndSkillsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testWeeklyGoalsUseWeekDeadlinesRewardsAndLinking() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        let deadline = try XCTUnwrap(QuestPeriod.weekly.defaultDeadline(from: now, calendar: calendar))
        XCTAssertEqual(calendar.component(.weekday, from: try XCTUnwrap(deadline.date(in: calendar))), 1)
        XCTAssertNil(QuestPeriod.daily.defaultDeadline(from: now, calendar: calendar))

        XCTAssertTrue(QuestPeriod.daily.canCount(toward: .weekly))
        XCTAssertTrue(QuestPeriod.weekly.canCount(toward: .monthly))
        XCTAssertTrue(QuestPeriod.weekly.canCount(toward: .yearly))
        XCTAssertFalse(QuestPeriod.monthly.canCount(toward: .weekly))
        XCTAssertFalse(QuestPeriod.yearly.canCount(toward: .yearly))

        var profile = Profile()
        let day = QuestDay(now)
        var goal = Quest(title: "Run 20 km", start: day)
        goal.period = .weekly
        goal.measure = .number
        goal.target = 20
        goal.deadline = QuestPeriod.weekly.defaultDeadline(from: now)
        try profile.questBook.save(goal, today: day)
        var run = Quest(title: "Morning run", start: day)
        run.parentID = goal.id
        run.parentCredit = 5
        try profile.questBook.save(run, today: day)
        try profile.questBook.setStatus(.complete, for: run.id, at: now)
        XCTAssertEqual(profile.questBook.total(for: goal, on: day), 5)
        XCTAssertEqual(profile.questBook.visible(.weekly, today: day).map(\.id), [goal.id])
        XCTAssertEqual(profile.progression.settings.reward(for: goal), Reward(xp: 150, gold: 30))

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.questBook.quests.first { $0.id == goal.id }?.period, .weekly)
    }

    func testRewardSettingsSavedBeforeWeeklyGoalsStillDecode() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(RewardSettings())) as? [String: Any])
        json.removeValue(forKey: "weekly")
        let settings = try JSONDecoder().decode(RewardSettings.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(settings.weekly)
        var goal = Quest(title: "Weekly review")
        goal.period = .weekly
        XCTAssertEqual(settings.reward(for: goal), RewardSettings.defaultWeekly)
    }

    func testStarterSkillsAreAddedOnceAndNeverReplaceExistingSkills() throws {
        var fresh = Progression()
        fresh.addStarterSkills()
        XCTAssertEqual(fresh.skills.map(\.name), Skill.starters.map(\.name))
        XCTAssertEqual(Set(fresh.skills.map(\.id)).count, Skill.starters.count)
        fresh.skills.removeAll()
        fresh.addStarterSkills()
        XCTAssertTrue(fresh.skills.isEmpty, "Deleted starter skills must not come back")

        var custom = Progression()
        try custom.saveSkill(Skill(name: "Guitar"))
        custom.addStarterSkills()
        XCTAssertEqual(custom.skills.map(\.name), ["Guitar"])
        XCTAssertEqual(custom.starterSkillsAdded, true)
    }

    func testSharedStorageAdoptsEarlierLocalProfileWithoutOverwriting() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: UUID().uuidString)
        let local = ProfileStore(folder: root.appending(path: "local"))
        let shared = ProfileStore(folder: root.appending(path: "shared"))
        try local.update { $0.characterName = "Local" }
        XCTAssertTrue(try shared.adopt(from: local.folder))
        XCTAssertEqual(try shared.read().characterName, "Local")
        XCTAssertTrue(files.fileExists(atPath: local.folder.appending(path: "profile-moved-to-shared.json").path(percentEncoded: false)))
        XCTAssertFalse(files.fileExists(atPath: local.folder.appending(path: "profile.json").path(percentEncoded: false)))

        try local.update { $0.characterName = "Newer local" }
        XCTAssertFalse(try shared.adopt(from: local.folder))
        XCTAssertEqual(try shared.read().characterName, "Local")
        XCTAssertEqual(ProfileStore.groupID, ProfileStore.defaultGroupID)
    }
}
