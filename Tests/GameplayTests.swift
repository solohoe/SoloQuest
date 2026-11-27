import Foundation
import XCTest
@testable import SoloQuest

final class GameplayTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testPurchasesAreIdempotentAndEquipmentRequiresOwnership() throws {
        var game = Gameplay()
        let item = try XCTUnwrap(Gear.catalog.first { $0.id == "reedcap" })
        XCTAssertThrowsError(try game.equip(item))
        XCTAssertThrowsError(try game.buy(item, available: 34, id: UUID()))
        let transaction = UUID()
        try game.buy(item, available: 35, id: transaction)
        try game.buy(item, available: 0, id: transaction)
        try game.buy(item, available: 35, id: UUID())
        XCTAssertEqual(game.spent, 35)
        XCTAssertEqual(game.purchases.count, 1)
        XCTAssertEqual(game.inventory[item.id], 1)
        try game.equip(item)
        XCTAssertEqual(game.equipped[.helmet], item.id)
        try game.equip(item)
        XCTAssertNil(game.equipped[.helmet])
    }

    func testReversalAfterSpendingCarriesDebtAndKeepsAchievement() throws {
        let day = QuestDay(now)
        var profile = Profile()
        var quest = Quest()
        quest.start = day
        quest.title = "Walk"
        try profile.questBook.save(quest, today: day)
        try profile.questBook.setStatus(.complete, for: quest.id, at: now)
        profile.reconcileGame(now: now)
        let item = try XCTUnwrap(Gear.catalog.first { $0.id == "reedcap" })
        try profile.game.buy(item, available: 70, id: UUID(), now: now)
        try profile.questBook.setStatus(.open, for: quest.id, at: now)
        profile.reconcileGame(now: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.availableGold, 0)
        XCTAssertEqual(profile.goldOwed, 25)
        XCTAssertEqual(profile.game.inventory[item.id], 1)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == "achievement-first" }.count, 1)
    }

    func testBossRequiresDamageAndRealGoalThenReversesAward() throws {
        let day = QuestDay(now)
        var profile = Profile()
        var quest = Quest()
        quest.title = "Earn certificate"
        quest.period = .monthly
        quest.start = day
        quest.deadline = day
        try profile.questBook.save(quest, today: day)
        var boss = Boss()
        boss.started = now
        boss.deadline = day
        boss.name = "The Guardian"
        boss.goal = quest.id
        boss.maximum = 10
        try profile.game.saveBoss(boss, quests: profile.questBook)
        var plan = StudyPlan()
        plan.bossID = boss.id
        try profile.study.log(plan: plan, minutes: 10, ended: now, now: now)
        XCTAssertFalse(profile.game.progress(boss, quests: profile.questBook, study: profile.study).won)
        try profile.questBook.setStatus(.complete, for: quest.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertTrue(profile.game.progress(boss, quests: profile.questBook, study: profile.study).won)
        XCTAssertEqual(profile.game.inventory["oathshield"], 1)
        XCTAssertTrue(profile.progression.ledger.contains { $0.id.hasPrefix("boss-") && $0.active })
        profile.study.sessions = []
        profile.reconcileGame(now: now)
        XCTAssertFalse(profile.game.progress(boss, quests: profile.questBook, study: profile.study).won)
        XCTAssertFalse(profile.progression.ledger.contains { $0.id.hasPrefix("boss-") && $0.active })
    }

    func testLevelMilestonesAndPerSkillCapesUnlock() throws {
        let day = QuestDay(now)
        var profile = Profile()
        let skill = Skill(name: "Astronomy", color: "purple")
        try profile.progression.saveSkill(skill)
        var quest = Quest()
        quest.start = day
        quest.title = "Observe"
        quest.skillWeights = [skill.id: 100]
        quest.customXP = LevelCurve.threshold(99)
        try profile.questBook.save(quest, today: day)
        try profile.questBook.setStatus(.complete, for: quest.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.game.inventory["ironblade"], 1)
        XCTAssertEqual(profile.game.inventory["cape-" + skill.id.uuidString], 1)
        XCTAssertNotNil(profile.game.unlocked["max"])
    }
}
