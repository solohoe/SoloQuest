import Foundation
import XCTest
@testable import SoloQuest

final class SeasonalCatalogTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ year: Int, _ month: Int, _ day: Int) throws -> QuestDay {
        QuestDay(try XCTUnwrap(QuestDay.calendar.date(from: DateComponents(year: year, month: month, day: day))))
    }

    func testSeasonWindowsFollowTheHemisphere() throws {
        let january = QuestDay(now)
        let winter = SeasonWindow.containing(january, southern: false)
        XCTAssertEqual(winter.season, .winter)
        XCTAssertEqual(winter.first, try day(2026, 12, 1))
        XCTAssertEqual(winter.last, try day(2027, 2, 28))
        XCTAssertEqual(winter.id, "season-n-winter-2026")
        let summer = SeasonWindow.containing(january, southern: true)
        XCTAssertEqual(summer.season, .summer)
        XCTAssertEqual(summer.first, try day(2026, 12, 1))
        XCTAssertEqual(summer.id, "season-s-summer-2026")
        let spring = SeasonWindow.containing(try day(2027, 4, 10), southern: false)
        XCTAssertEqual(spring.season, .spring)
        XCTAssertEqual(spring.first, try day(2027, 3, 1))
        XCTAssertEqual(spring.last, try day(2027, 5, 31))
        let southernSpring = SeasonWindow.containing(try day(2027, 10, 2), southern: true)
        XCTAssertEqual(southernSpring.season, .spring)
        XCTAssertEqual(southernSpring.first, try day(2027, 9, 1))
        XCTAssertEqual(Season.owning("maple-cape"), .autumn)
        XCTAssertEqual(Season.owning("snow-globe"), .winter)
    }

    func testSeasonalShopOnlySellsTheCurrentSeason() throws {
        var profile = Profile()
        profile.progression.putGameGrant(id: "seed", title: "Seed", reward: Reward(xp: 0, gold: 500), day: QuestDay(now))
        let receipt = UUID()
        try profile.buySeasonal("aurora-cape", receipt: receipt, now: now)
        try profile.buySeasonal("aurora-cape", receipt: receipt, now: now)
        XCTAssertEqual(profile.game.inventory["aurora-cape"], 1)
        XCTAssertEqual(profile.availableGold, 350)
        XCTAssertThrowsError(try profile.buySeasonal("aurora-cape", receipt: UUID(), now: now)) {
            XCTAssertEqual($0 as? SeasonError, .owned)
        }
        XCTAssertThrowsError(try profile.buySeasonal("maple-cape", receipt: UUID(), now: now)) {
            XCTAssertEqual($0 as? SeasonError, .outOfSeason)
        }
        profile.game.seasonSettings = SeasonSettings(enabled: true, southernHemisphere: true)
        try profile.buySeasonal("tide-cape", receipt: UUID(), now: now)
        profile.game.seasonSettings = SeasonSettings(enabled: false, southernHemisphere: true)
        XCTAssertThrowsError(try profile.buySeasonal("sun-hat", receipt: UUID(), now: now)) {
            XCTAssertEqual($0 as? SeasonError, .disabled)
        }
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.seasonSettings, profile.game.seasonSettings)
    }

    func testSeasonChallengeRewardsFollowReversalAndIgnoreManualLogs() throws {
        var profile = Profile()
        let today = QuestDay(now)
        let tasks = (1...SeasonChallenge.tasks).map { Quest(title: "Task \($0)", start: today) }
        for task in tasks { try profile.questBook.save(task, today: today) }
        for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: now) }
        try profile.study.log(plan: StudyPlan(), minutes: 600, ended: now, now: now)
        let window = profile.currentSeason(now: now)
        XCTAssertEqual(profile.seasonProgress(window).tasks, SeasonChallenge.tasks)
        XCTAssertEqual(profile.seasonProgress(window).focusMinutes, 0)
        XCTAssertFalse(profile.seasonProgress(window).complete)

        var plan = StudyPlan()
        plan.mode = .stopwatch
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(Double(SeasonChallenge.focusMinutes * 60)))
        profile.reconcileGame(now: now.addingTimeInterval(Double(SeasonChallenge.focusMinutes * 60)))
        XCTAssertEqual(profile.seasonProgress(window).completedOn, today)
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == window.id && $0.active }.count, 1)
        XCTAssertEqual(profile.game.inventory["snow-globe"], 1)

        try profile.questBook.setStatus(.open, for: tasks[0].id, at: now)
        profile.reconcileGame(now: now.addingTimeInterval(Double(SeasonChallenge.focusMinutes * 60)))
        XCTAssertFalse(profile.seasonProgress(window).complete)
        XCTAssertEqual(profile.progression.ledger.first { $0.id == window.id }?.active, false)
        XCTAssertEqual(profile.game.inventory["snow-globe"], 1)
    }
}
