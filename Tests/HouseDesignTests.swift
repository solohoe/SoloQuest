import SwiftUI
import XCTest
@testable import SoloQuest

/// Checks where the character goes at home and renders every house for review.
@MainActor
final class HouseDesignTests: XCTestCase {
    private let calendar = Calendar.current

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Date(timeIntervalSince1970: 1_800_000_000)) ?? .now
    }

    static func furnished(_ tier: Int, alternate: Bool = false) -> HomeState {
        let pieces: [(String, Int, Int)]
        switch (tier, alternate) {
        case (1, _): pieces = [("fern", 0, 0), ("bed", 1, 0), ("cushions", 0, 2), ("chest", 2, 2)]
        case (2, _): pieces = [("bookshelf", 0, 0), ("lamp", 2, 0), ("fern", 3, 0), ("rug", 1, 1), ("armchair", 0, 2), ("stool", 3, 2)]
        case (3, _): pieces = [("fireplace", 0, 0), ("clock", 2, 0), ("painting", 3, 0), ("rug", 0, 1), ("sofa", 0, 2),
                               ("table", 2, 2), ("cushions", 0, 3), ("petbed", 3, 3)]
        case (4, _): pieces = [("piano", 0, 0), ("starmap", 2, 0), ("trophy", 4, 0), ("rug", 1, 2), ("armchair", 0, 3),
                               ("aquarium", 4, 2), ("recordplayer", 3, 3)]
        case (_, false): pieces = [("bed", 0, 0), ("bookshelf", 2, 0), ("fireplace", 4, 0), ("lamp", 5, 1), ("rug", 2, 2),
                                   ("sofa", 0, 2), ("petbed", 4, 2), ("fern", 0, 3), ("cushions", 5, 3)]
        default: pieces = [("stove", 0, 0), ("clock", 2, 0), ("piano", 3, 0), ("aquarium", 5, 0), ("desk", 0, 1),
                           ("lanternpost", 5, 1), ("table", 1, 2), ("stool", 0, 2), ("arcade", 5, 2), ("starmap", 3, 2),
                           ("recordplayer", 4, 3), ("trophy", 0, 3)]
        }
        var home = HomeState(tier: tier)
        home.placements = pieces.map { HomePlacement(decorID: $0.0, column: $0.1, row: $0.2) }
        return home
    }

    func testEveryCatalogPieceAndFurnishedLayoutIsValid() throws {
        XCTAssertEqual(Set(HomeDecor.catalog.map(\.id)).count, HomeDecor.catalog.count)
        XCTAssertEqual(HomeTier.all.last?.name, "Hilltop Manor")
        var drawn = Set<String>()
        for (tier, alternate) in [(1, false), (2, false), (3, false), (4, false), (5, false), (5, true)] {
            let home = Self.furnished(tier, alternate: alternate)
            var check = HomeState(tier: tier)
            for placement in home.placements {
                let width = try XCTUnwrap(HomeDecor.find(placement.decorID)).width
                XCTAssertLessThanOrEqual(placement.column + width, home.layout.columns, placement.decorID)
                XCTAssertLessThan(placement.row, home.layout.rows, placement.decorID)
                for column in placement.column..<placement.column + width {
                    XCTAssertNil(check.occupant(column: column, row: placement.row), "\(placement.decorID) overlaps in tier \(tier)")
                }
                check.placements.append(placement)
                drawn.insert(placement.decorID)
            }
        }
        XCTAssertEqual(drawn, Set(HomeDecor.catalog.map(\.id)), "The previews show every piece")
    }

    func testCharacterGoesToFittingFurnitureAndSleepsInBed() throws {
        let home = Self.furnished(5)
        let night = HouseLife.spot(in: home, at: at(23, 30), step: 0, allDone: false, calendar: calendar)
        XCTAssertEqual(night.emote, .sleep)
        XCTAssertEqual(night.bed, home.placements.first { $0.decorID == "bed" }?.id)

        for step in 0..<12 {
            let spot = HouseLife.spot(in: home, at: at(13), step: step, allDone: false, calendar: calendar)
            XCTAssertNil(spot.bed)
            XCTAssertNotEqual(spot.emote, .sleep)
            let column = Int(spot.column.rounded(.down)), row = Int(spot.row)
            XCTAssertNil(home.occupant(column: column, row: row), "Stands on a free tile")
        }
        let resting = (0..<6).map { HouseLife.spot(in: home, at: at(13), step: $0, allDone: false, calendar: calendar) }
            .first { $0.emote == .rest }
        let rest = try XCTUnwrap(resting)
        let column = Int(rest.column.rounded(.down)), row = Int(rest.row)
        let seats = home.placements.filter { ["sofa", "armchair", "fireplace", "cushions", "stool"].contains($0.decorID) }
        XCTAssertTrue(seats.contains { seat in
            let width = HomeDecor.find(seat.decorID)?.width ?? 1
            return (seat.row == row && (column == seat.column + width || column == seat.column - 1))
                || (seat.row + 1 == row && column == seat.column)
        }, "Rests next to a seat or the fire")
        XCTAssertEqual(HouseLife.spot(in: home, at: at(13), step: 0, allDone: true, calendar: calendar).emote, .cheer)

        // A full room still leaves the character somewhere to stand, and an empty tent works without a bed.
        var full = HomeState(tier: 1)
        for row in 0..<3 { for column in 0..<3 { full.placements.append(HomePlacement(decorID: "fern", column: column, row: row)) } }
        XCTAssertEqual(HouseLife.spot(in: full, at: at(13), step: 2, allDone: false, calendar: calendar).row, 2.6, accuracy: 0.001)
        XCTAssertEqual(HouseLife.spot(in: HomeState(), at: at(2), step: 0, allDone: false, calendar: calendar).emote, .sleep)

        // Walking blends between spots right after a change, then settles.
        let start = Date(timeIntervalSinceReferenceDate: Double(HouseLife.step(at: at(13))) * HouseLife.period)
        let settled = HouseView.moment(home: home, at: start.addingTimeInterval(5), allDone: false, still: false).spot
        XCTAssertEqual(settled, HouseLife.spot(in: home, at: start, step: HouseLife.step(at: start), allDone: false))
        XCTAssertEqual(HouseView.moment(home: home, at: start, allDone: false, still: true).bob, 0)
    }

    func testRenderEveryHouse() throws {
        let appearance = SampleData.profile().game.appearance
        var day: [(String, UIImage)] = []
        var night: [(String, UIImage)] = []
        for (tier, alternate) in [(1, false), (2, false), (3, false), (4, false), (5, false), (5, true)] {
            let home = Self.furnished(tier, alternate: alternate)
            let name = home.layout.name + (alternate ? " 2" : "")
            for (hour, step) in [(13, tier), (23, 0)] {
                let date = at(hour, 30)
                let spot = HouseLife.spot(in: home, at: date, step: step, allDone: false, calendar: calendar)
                let view = HouseScene(home: home, appearance: appearance, spot: spot, date: date).frame(width: 340, height: 300)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1.5
                let image = try XCTUnwrap(renderer.uiImage)
                if hour == 13 { day.append((name + " · " + spot.activity, image)) } else { night.append((name + " · " + spot.activity, image)) }
            }
        }
        attach("house-day", day)
        attach("house-night", night)

        // The character trying each activity in the furnished cottage.
        var activities: [(String, UIImage)] = []
        let cottage = Self.furnished(3)
        for step in 0..<6 {
            let spot = HouseLife.spot(in: cottage, at: at(15), step: step, allDone: false, calendar: calendar)
            let view = HouseScene(home: cottage, appearance: appearance, spot: spot, date: at(15)).frame(width: 340, height: 300)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            activities.append((spot.activity, try XCTUnwrap(renderer.uiImage)))
        }
        attach("house-activities", activities)
    }

    private func attach(_ name: String, _ images: [(String, UIImage)]) {
        let width: CGFloat = 1_100, margin: CGFloat = 20, gap: CGFloat = 24, caption: CGFloat = 30
        var frames: [CGRect] = []
        var x = margin, y = margin, row: CGFloat = 0
        for (_, image) in images {
            if x > margin && x + image.size.width > width - margin { x = margin; y += row + caption + gap; row = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: image.size))
            x += image.size.width + gap
            row = max(row, image.size.height)
        }
        let height = y + row + caption + margin
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let canvas = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemGroupedBackground.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for ((title, image), frame) in zip(images, frames) {
                image.draw(in: frame)
                (title as NSString).draw(at: CGPoint(x: frame.minX, y: frame.maxY + 5),
                                         withAttributes: [.font: UIFont.systemFont(ofSize: 18, weight: .medium), .foregroundColor: UIColor.black])
            }
        }
        let attachment = XCTAttachment(image: canvas)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
