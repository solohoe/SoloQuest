import SwiftUI
import WidgetKit
import XCTest
@testable import SoloQuest

/// Renders each widget at its real size from the sample profile and attaches the images for review.
@MainActor
final class WidgetDesignTests: XCTestCase {
    private struct Case {
        let name: String
        let variant: QuestWidgetVariant
        let family: WidgetFamily
        let size: CGSize
    }

    private let cases: [Case] = [
        Case(name: "lock-tasks", variant: .checklist, family: .accessoryRectangular, size: CGSize(width: 172, height: 76)),
        Case(name: "lock-character", variant: .character, family: .accessoryRectangular, size: CGSize(width: 172, height: 76)),
        Case(name: "lock-progress", variant: .progress, family: .accessoryRectangular, size: CGSize(width: 172, height: 76)),
        Case(name: "lock-next", variant: .next, family: .accessoryRectangular, size: CGSize(width: 172, height: 76)),
        Case(name: "lock-level-circle", variant: .character, family: .accessoryCircular, size: CGSize(width: 76, height: 76)),
        Case(name: "lock-tasks-circle", variant: .progress, family: .accessoryCircular, size: CGSize(width: 76, height: 76)),
        Case(name: "lock-inline", variant: .progress, family: .accessoryInline, size: CGSize(width: 260, height: 22)),
        Case(name: "home-character", variant: .character, family: .systemSmall, size: CGSize(width: 170, height: 170)),
        Case(name: "home-progress", variant: .progress, family: .systemSmall, size: CGSize(width: 170, height: 170)),
        Case(name: "home-next", variant: .next, family: .systemSmall, size: CGSize(width: 170, height: 170)),
        Case(name: "home-today", variant: .today, family: .systemMedium, size: CGSize(width: 364, height: 170)),
        Case(name: "home-checklist", variant: .checklist, family: .systemMedium, size: CGSize(width: 364, height: 170)),
        Case(name: "home-today-large", variant: .today, family: .systemLarge, size: CGSize(width: 364, height: 382))
    ]

    func testRenderEveryWidget() throws {
        let profile = SampleData.profile()
        let data = WidgetQuestData(profile: profile, at: .now)
        XCTAssertGreaterThan(data.quests.count, 0)
        XCTAssertTrue((0...1).contains(data.levelProgress))
        XCTAssertNotNil(data.xpToNextLevel)

        var sheet: [(String, UIImage)] = []
        for item in cases {
            let accessory = item.family == .accessoryRectangular || item.family == .accessoryCircular || item.family == .accessoryInline
            let view = SoloQuestWidgetView(data: data, variant: item.variant, family: item.family)
                .padding(accessory ? 0 : 16)
                .frame(width: item.size.width, height: item.size.height)
                .background(accessory ? Color.clear : Color(.secondarySystemBackground), in: .rect(cornerRadius: accessory ? 0 : 22))
                .foregroundStyle(accessory ? Color.white : Color.primary)
                .environment(\.colorScheme, accessory ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage, "Couldn't render \(item.name)")
            sheet.append((item.name, image))
        }

        // One review sheet: Lock Screen widgets on a gray wallpaper, then Home Screen widgets.
        let width: CGFloat = 820
        let canvas = UIGraphicsImageRenderer(size: CGSize(width: width, height: 1_500)).image { context in
            UIColor(white: 0.42, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: 560))
            UIColor.systemGroupedBackground.setFill()
            context.fill(CGRect(x: 0, y: 560, width: width, height: 940))
            var x: CGFloat = 20, y: CGFloat = 20, row: CGFloat = 0
            for (name, image) in sheet {
                let size = CGSize(width: image.size.width / 3 * 1.5, height: image.size.height / 3 * 1.5)
                if name.hasPrefix("home") && y < 560 { x = 20; y = 580; row = 0 }
                if x + size.width > width - 20 { x = 20; y += row + 30; row = 0 }
                image.draw(in: CGRect(origin: CGPoint(x: x, y: y), size: size))
                (name as NSString).draw(at: CGPoint(x: x, y: y + size.height + 4),
                                        withAttributes: [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black])
                x += size.width + 24
                row = max(row, size.height)
            }
        }
        let attachment = XCTAttachment(image: canvas)
        attachment.name = "widget-designs"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
