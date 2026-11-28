import Foundation
import XCTest
@testable import SoloQuest

final class CollectionLogTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date { now.addingTimeInterval(Double(offset) * 86_400) }

    func testLogKeepsLifetimeHistoryWithBestKnownDates() throws {
        var profile = Profile()
        let start = QuestDay(now)
        profile.beginJourney(now: now)
        let tasks = (1...5).map { Quest(title: "Task \($0)", start: start) }
        for task in tasks { try profile.questBook.save(task, today: start) }
        for offset in 0..<3 {
            for task in tasks { try profile.questBook.setStatus(.complete, for: task.id, at: day(offset)) }
        }
        profile.reconcileGame(now: day(2))
        let log = try XCTUnwrap(profile.game.collectionLog)
        XCTAssertEqual(log["region:market"], QuestDay(day(2)).date())
        XCTAssertEqual(log["region:meadow"], start.date())
        XCTAssertEqual(log["achievement:first"], profile.game.unlocked["first"]?.date)
        XCTAssertNotNil(log["gear:river-lantern"])

        let cap = try XCTUnwrap(Gear.catalog.first { $0.id == "reedcap" })
        try profile.game.buy(cap, available: profile.availableGold, id: UUID(), now: day(2).addingTimeInterval(60))
        profile.reconcileGame(now: day(2).addingTimeInterval(120))
        XCTAssertEqual(profile.game.collectionLog?["gear:reedcap"], day(2).addingTimeInterval(60))

        for task in tasks { try profile.questBook.setStatus(.open, for: task.id, at: day(2)) }
        profile.reconcileGame(now: day(2).addingTimeInterval(180))
        XCTAssertNil(profile.worldProgress().regions.first { $0.id == "market" }?.reachedOn)
        let market = try XCTUnwrap(profile.collectionEntries().first { $0.id == "region:market" })
        XCTAssertEqual(market.found, QuestDay(day(2)).date())
        XCTAssertEqual(market.category, .regions)

        let entries = profile.collectionEntries()
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        XCTAssertFalse(entries.contains { $0.id == "gear:fox" || $0.id == "gear:stew" })
        XCTAssertEqual(entries.filter { $0.category == .pets }.count, PetSpecies.all.count * 4)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.game.collectionLog, profile.game.collectionLog)
    }

    func testCompletionMilestonesPayOnceFromThePermanentLog() throws {
        var profile = Profile()
        let ids = profile.collectionEntries().map(\.id)
        let quarter = (ids.count * 25 + 99) / 100
        profile.game.collectionLog = Dictionary(uniqueKeysWithValues: ids.prefix(quarter).enumerated().map {
            ($0.element, now.addingTimeInterval(Double($0.offset) * 60))
        })
        profile.game.collectionLog?["unknown:retired-item"] = now
        profile.reconcileCollectionLog(now: day(1))
        profile.reconcileCollectionLog(now: day(1))
        let grants = profile.progression.ledger.filter { $0.id.hasPrefix("collection-") }
        XCTAssertEqual(grants.map(\.id), ["collection-25"])
        XCTAssertEqual(grants.first?.day, QuestDay(now.addingTimeInterval(Double(quarter - 1) * 60)))
        XCTAssertEqual(grants.first?.reward, CollectionMilestones.rewards[0])

        profile.reconcileGame(now: day(1))
        XCTAssertEqual(profile.progression.ledger.first { $0.id == "collection-25" }?.active, true)
    }
}
