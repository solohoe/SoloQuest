import Foundation
import XCTest
@testable import SoloQuest

final class RealLifeRewardTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testClaimsSpendGoldOnceAndUndoKeepsTheReceipt() throws {
        var profile = Profile()
        profile.progression.putGameGrant(id: "seed", title: "Seed", reward: Reward(xp: 0, gold: 200), day: QuestDay(now))
        var reward = RealReward(title: "  Movie night ", cost: 150, cooldown: .weekly)
        reward.created = now.addingTimeInterval(-60)
        try profile.saveRealReward(reward)
        XCTAssertEqual(profile.realRewards.rewards.first?.title, "Movie night")

        let claim = UUID()
        try profile.redeemRealReward(reward.id, claim: claim, now: now)
        try profile.redeemRealReward(reward.id, claim: claim, now: now)
        XCTAssertEqual(profile.realRewards.redemptions.count, 1)
        XCTAssertEqual(profile.availableGold, 50)
        guard case .cooling = profile.realRewardState(reward, now: now.addingTimeInterval(86_400)) else {
            return XCTFail("A weekly reward should cool down until the next week")
        }
        XCTAssertEqual(profile.realRewardState(reward, now: now.addingTimeInterval(4 * 86_400)), .ready)
        XCTAssertThrowsError(try profile.redeemRealReward(reward.id, claim: UUID(), now: now)) {
            XCTAssertEqual($0 as? RealRewardError, .unavailable)
        }

        profile.refundRealReward(claim, now: now)
        profile.refundRealReward(claim, now: now.addingTimeInterval(5))
        XCTAssertEqual(profile.availableGold, 200)
        XCTAssertEqual(profile.realRewards.redemptions.count, 1)
        XCTAssertEqual(profile.realRewards.redemptions.first?.refunded, now)
        XCTAssertEqual(profile.realRewardState(reward, now: now), .ready)

        reward.cost = 500
        try profile.saveRealReward(reward)
        XCTAssertEqual(profile.realRewards.rewards.first?.created, now.addingTimeInterval(-60))
        XCTAssertThrowsError(try profile.redeemRealReward(reward.id, claim: UUID(), now: now)) {
            XCTAssertEqual($0 as? RealRewardError, .funds)
        }

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.realRewards, profile.game.realRewards)
        profile.removeRealReward(reward.id)
        XCTAssertEqual(profile.realRewards.rewards.first?.archived, true)
        XCTAssertEqual(profile.realRewardState(profile.realRewards.rewards[0], now: now), .archived)
    }

    func testCountedRequirementsFollowReversalsAndRestartAfterEachClaim() throws {
        var profile = Profile()
        let day = QuestDay(now)
        let first = Quest(title: "Read", start: day)
        let second = Quest(title: "Walk", start: day)
        try profile.questBook.save(first, today: day)
        try profile.questBook.save(second, today: day)
        var coffee = RealReward(title: "Coffee", cost: 0, requirement: .completedTasks, target: 2)
        coffee.created = now.addingTimeInterval(-60)
        try profile.saveRealReward(coffee)

        try profile.questBook.setStatus(.complete, for: first.id, at: now)
        XCTAssertEqual(profile.realRewardState(coffee, now: now), .locked(progress: 1, target: 2))
        try profile.questBook.setStatus(.complete, for: second.id, at: now)
        XCTAssertEqual(profile.realRewardState(coffee, now: now), .ready)
        try profile.questBook.setStatus(.open, for: second.id, at: now)
        XCTAssertEqual(profile.realRewardState(coffee, now: now), .locked(progress: 1, target: 2))
        try profile.questBook.setStatus(.complete, for: second.id, at: now.addingTimeInterval(10))
        try profile.redeemRealReward(coffee.id, claim: UUID(), now: now.addingTimeInterval(20))
        XCTAssertEqual(profile.realRewardState(coffee, now: now.addingTimeInterval(30)), .locked(progress: 0, target: 2))

        XCTAssertThrowsError(try profile.saveRealReward(RealReward(title: "Trip", requirement: .goal))) {
            XCTAssertEqual($0 as? RealRewardError, .goal)
        }
        XCTAssertThrowsError(try profile.saveRealReward(RealReward(title: " "))) {
            XCTAssertEqual($0 as? RealRewardError, .title)
        }
        var trip = RealReward(title: "Trip", cost: 0, requirement: .goal, goalID: first.id, repeatable: false)
        trip.created = now.addingTimeInterval(-60)
        try profile.saveRealReward(trip)
        XCTAssertEqual(profile.realRewardState(trip, now: now), .ready)
        try profile.redeemRealReward(trip.id, claim: UUID(), now: now)
        XCTAssertEqual(profile.realRewardState(trip, now: now), .claimed)
        XCTAssertThrowsError(try profile.redeemRealReward(trip.id, claim: UUID(), now: now))
    }

    func testTimedFocusCountsAndManualLogsDoNot() throws {
        var profile = Profile()
        var reward = RealReward(title: "Gaming hour", cost: 0, requirement: .focusMinutes, target: 10)
        reward.created = now.addingTimeInterval(-60)
        try profile.saveRealReward(reward)
        try profile.study.log(plan: StudyPlan(), minutes: 120, ended: now, now: now)
        XCTAssertEqual(profile.realRewardState(reward, now: now), .locked(progress: 0, target: 10))
        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(600))
        XCTAssertEqual(profile.realRewardState(reward, now: now.addingTimeInterval(600)), .ready)
    }

    func testClaimsSurviveRewardReversalAsOwedGold() throws {
        var profile = Profile()
        let day = QuestDay(now)
        let task = Quest(title: "Study", start: day)
        try profile.questBook.save(task, today: day)
        try profile.questBook.setStatus(.complete, for: task.id, at: now)
        profile.reconcileGame(now: now)
        let gold = profile.availableGold
        XCTAssertGreaterThan(gold, 0)
        var reward = RealReward(title: "Snack", cost: gold)
        reward.created = now.addingTimeInterval(-60)
        try profile.saveRealReward(reward)
        try profile.redeemRealReward(reward.id, claim: UUID(), now: now)
        profile.reconcileGame(now: now)
        XCTAssertEqual(profile.availableGold, 0)
        XCTAssertNotNil(profile.game.unlocked["treat"])

        try profile.questBook.setStatus(.open, for: task.id, at: now)
        profile.reconcileGame(now: now)
        XCTAssertLessThan(profile.progression.gold, gold)
        XCTAssertEqual(profile.goldOwed, gold - profile.progression.gold)
        XCTAssertEqual(profile.realRewards.redemptions.filter(\.active).count, 1)
    }

    func testLegacyProfilesLoadWithoutRewardsAndBackupsRejectOrphanReceipts() throws {
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Profile())) as? [String: Any])
        raw["version"] = 18
        let legacy = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: raw))
        XCTAssertEqual(legacy.version, Profile.currentVersion)
        XCTAssertNil(legacy.game.realRewards)
        XCTAssertEqual(legacy.game.spent, 0)

        var profile = Profile()
        profile.game.realRewards = RealRewardShelf(redemptions: [
            RealRewardRedemption(id: UUID(), rewardID: UUID(), title: "Lost", cost: 10, date: now, day: QuestDay(now))
        ])
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(profile))) {
            XCTAssertEqual($0 as? BackupError, .invalidData)
        }
    }
}
