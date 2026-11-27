import Foundation
import XCTest
@testable import SoloQuest

final class SkillRoadmapTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testPrerequisitesRequireConfirmationAndPreventCycles() throws {
        var progression = Progression()
        let skill = Skill(name: "Photography")
        try progression.saveSkill(skill)
        var first = LearningMilestone(title: "Lighting fundamentals")
        let second = LearningMilestone(title: "Portfolio review", kind: .exercise, prerequisites: [first.id])
        try progression.saveLearningMilestone(first, skillID: skill.id)
        try progression.saveLearningMilestone(second, skillID: skill.id)
        XCTAssertThrowsError(try progression.confirmLearningMilestone(second.id, skillID: skill.id, completed: true))
        first.prerequisites = [second.id]
        XCTAssertThrowsError(try progression.saveLearningMilestone(first, skillID: skill.id))
        XCTAssertEqual(progression.skills.first?.roadmapRows.map(\.depth), [0, 1])
        try progression.confirmLearningMilestone(first.id, skillID: skill.id, completed: true, at: now)
        try progression.confirmLearningMilestone(second.id, skillID: skill.id, completed: true, at: now)
        XCTAssertThrowsError(try progression.confirmLearningMilestone(first.id, skillID: skill.id, completed: false))
    }

    func testMilestoneRewardsAreReversibleAndRetainTheirOriginalAmount() throws {
        var profile = Profile()
        let skill = Skill(name: "Music")
        try profile.progression.saveSkill(skill)
        var node = LearningMilestone(title: "Complete recital", kind: .certification, reward: Reward(xp: 60, gold: 20))
        try profile.progression.saveLearningMilestone(node, skillID: skill.id)
        try profile.progression.confirmLearningMilestone(node.id, skillID: skill.id, completed: true, at: now)
        profile.reconcileGame(now: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.progression.xp(for: skill.id), 60)
        XCTAssertEqual(profile.availableGold, 20)
        node.reward = Reward(xp: 0, gold: 0)
        try profile.progression.saveLearningMilestone(node, skillID: skill.id)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.availableGold, 20)
        try profile.progression.confirmLearningMilestone(node.id, skillID: skill.id, completed: false)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.availableGold, 0)
        try profile.progression.confirmLearningMilestone(node.id, skillID: skill.id, completed: true, at: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.availableGold, 20)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id.hasPrefix("learning-") }.count, 1)
        XCTAssertEqual(try ProfileBackup.decode(ProfileBackup.encode(profile)).profile.progression, profile.progression)
    }

    func testLinkedQuestDoesNotConfirmLearningMilestone() throws {
        var profile = Profile()
        let skill = Skill(name: "Art")
        try profile.progression.saveSkill(skill)
        let day = QuestDay(now)
        let quest = Quest(title: "Work on portfolio", start: day)
        try profile.questBook.save(quest, today: day)
        let node = LearningMilestone(title: "Portfolio accepted", questIDs: [quest.id],
                                     resources: ["https://example.com/portfolio"])
        try profile.progression.saveLearningMilestone(node, skillID: skill.id)
        try profile.questBook.setStatus(.complete, for: quest.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertNil(profile.progression.skills.first?.learningNodes.first?.confirmedAt)
        XCTAssertNil(LearningMilestone.resourceURL("file:///private/resource"))
    }
}
