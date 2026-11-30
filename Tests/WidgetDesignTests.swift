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
        Case(name: "home-today-large", variant: .today, family: .systemLarge, size: CGSize(width: 364, height: 382)),
        Case(name: "home-tasks-large", variant: .checklist, family: .systemLarge, size: CGSize(width: 364, height: 382))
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
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage, "Couldn't render \(item.name)")
            sheet.append((item.name, image))
        }

        // The Lock Screen tasks widget with each pose, and the character large on its own.
        var poses: [(String, UIImage)] = []
        var figures: [(String, UIImage)] = []
        var colored: [(String, UIImage)] = []
        for emote in WidgetEmote.allCases {
            let widget = SoloQuestWidgetView(data: data, variant: .checklist, family: .accessoryRectangular, emote: emote)
                .frame(width: 172, height: 76)
                .foregroundStyle(Color.white)
                .environment(\.colorScheme, .dark)
            let figure = WidgetCharacterFigure(appearance: profile.game.appearance, emote: emote).frame(width: 100, height: 140)
            let color = WidgetCharacterFigure(appearance: profile.game.appearance, emote: emote, monochrome: false)
                .frame(width: 100, height: 140)
            for (view, list) in [(AnyView(widget), 0), (AnyView(figure), 1), (AnyView(color), 2)] {
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.uiImage)
                switch list {
                case 0: poses.append((emote.rawValue, image))
                case 1: figures.append((emote.rawValue, image))
                default: colored.append((emote.rawValue, image))
                }
            }
        }
        attach("widgets-lock-poses", poses, background: UIColor(white: 0.38, alpha: 1), label: .white)
        attach("character-poses", figures, background: UIColor(white: 0.38, alpha: 1), label: .white)
        attach("character-poses-color", colored, background: .systemGroupedBackground, label: .black)

        // The full-width Home Screen tasks widget at four times of day, showing the sky behind the character.
        var scenes: [(String, UIImage)] = []
        let calendar = QuestDay.calendar
        for (label, hour) in [("morning", 8), ("day", 13), ("evening", 18), ("night", 22)] {
            let moment = calendar.date(bySettingHour: hour, minute: 5, second: 0, of: .now) ?? .now
            let view = SoloQuestWidgetView(data: data, variant: .checklist, family: .systemMedium, date: moment)
                .padding(16)
                .frame(width: 364, height: 170)
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 22))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1.4
            scenes.append(("tasks-" + label, try XCTUnwrap(renderer.uiImage)))
        }
        attach("widgets-home-scenes", scenes, background: .systemGroupedBackground, label: .black)

        // Review sheets at twice the real size: Lock Screen widgets on a gray wallpaper, Home Screen widgets on light.
        attach("widgets-lock", sheet.filter { $0.0.hasPrefix("lock") }, background: UIColor(white: 0.38, alpha: 1), label: .white)
        attach("widgets-home-small", sheet.filter { ["home-character", "home-progress", "home-next"].contains($0.0) },
               background: .systemGroupedBackground, label: .black)
        attach("widgets-home-medium", sheet.filter { ["home-today", "home-checklist"].contains($0.0) },
               background: .systemGroupedBackground, label: .black)
        attach("widgets-home-large", sheet.filter { $0.0 == "home-tasks-large" }, background: .systemGroupedBackground, label: .black)
    }

    private func attach(_ name: String, _ images: [(String, UIImage)], background: UIColor, label: UIColor) {
        let width: CGFloat = 1_100, margin: CGFloat = 24, gap: CGFloat = 28, caption: CGFloat = 34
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
            background.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for ((title, image), frame) in zip(images, frames) {
                image.draw(in: frame)
                (title as NSString).draw(at: CGPoint(x: frame.minX, y: frame.maxY + 6),
                                         withAttributes: [.font: UIFont.systemFont(ofSize: 20, weight: .medium), .foregroundColor: label])
            }
        }
        let attachment = XCTAttachment(image: canvas)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
