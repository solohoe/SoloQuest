import SwiftUI

/// What the widget character is doing. Widgets can't animate continuously, so the pose changes between timeline
/// entries every few minutes and reacts to your day.
enum WidgetEmote: String, CaseIterable {
    case idle, wave, cheer, flex, stretch, think, study, rest, sleep

    var caption: String {
        switch self {
        case .idle: "standing by"
        case .wave: "waving"
        case .cheer: "cheering"
        case .flex: "flexing"
        case .stretch: "stretching"
        case .think: "thinking"
        case .study: "reading"
        case .rest: "taking a break"
        case .sleep: "sleeping"
        }
    }

    /// Picks a pose for a moment in the day: asleep at night, celebrating right after a completion or when the day
    /// is done, stretching in the morning, resting more in the evening, and otherwise cycling through everyday poses
    /// every 15 minutes.
    static func choose(for data: WidgetQuestData, at date: Date, calendar: Calendar = QuestDay.calendar) -> WidgetEmote {
        let hour = calendar.component(.hour, from: date)
        if hour < 6 || hour >= 23 { return .sleep }
        let slot = Int(date.timeIntervalSinceReferenceDate / 900)
        let allDone = !data.quests.isEmpty && data.open.isEmpty
        if let last = data.lastCompletion, date >= last, date.timeIntervalSince(last) < 15 * 60 {
            return allDone ? .cheer : .flex
        }
        if allDone { return [.cheer, .rest, .wave, .flex][slot % 4] }
        if hour < 9 { return [.stretch, .wave][slot % 2] }
        if hour >= 20 { return [.rest, .think, .rest, .idle][slot % 4] }
        return [.wave, .idle, .think, .study, .rest, .idle][slot % 6]
    }
}

/// A flat, faceted figure in the style of the 3D character, drawn with shapes so it works in widgets.
/// On the Lock Screen it uses one tint with shading; elsewhere it uses the character's colors.
struct WidgetCharacterFigure: View {
    let appearance: Appearance
    let emote: WidgetEmote
    /// True on the Lock Screen, where iOS shows widgets in a single tint.
    var monochrome = true

    private struct Pose {
        var leftArm: (Double, Double) = (8, 4)
        var rightArm: (Double, Double) = (8, 4)
        var leftLeg: Double = 4
        var rightLeg: Double = 4
        /// Shin angles; by default they follow the thighs.
        var shins: Double?
        var lift: Double = 0
        var tilt: Double = 0
        var eyesClosed = false
    }

    private var pose: Pose {
        switch emote {
        case .idle: Pose()
        case .wave: Pose(rightArm: (135, 165), tilt: -4)
        case .cheer: Pose(leftArm: (150, 165), rightArm: (150, 165), leftLeg: 16, rightLeg: 16, lift: -7)
        case .flex: Pose(leftArm: (82, 176), rightArm: (82, 176), leftLeg: 10, rightLeg: 10)
        case .stretch: Pose(leftArm: (168, 178), rightArm: (168, 178), lift: -3, eyesClosed: true)
        case .think: Pose(leftArm: (6, 2), rightArm: (-22, -170), tilt: 8)
        case .study: Pose(leftArm: (12, -92), rightArm: (12, -92), tilt: 6)
        case .rest: Pose(leftArm: (30, 10), rightArm: (20, -100), leftLeg: 80, rightLeg: 80, shins: -40, lift: 20, tilt: -4,
                         eyesClosed: true)
        case .sleep: Pose(leftArm: (2, 0), rightArm: (2, 0), lift: 2, tilt: 18, eyesClosed: true)
        }
    }

    var body: some View {
        Canvas { context, size in
            // Fit the figure's height, so it fills the widget; side effects like sparkles may crop slightly.
            let scale = size.height / 132
            context.translateBy(x: (size.width - 100 * scale) / 2, y: -2 * scale)
            context.scaleBy(x: scale, y: scale)
            draw(in: &context)
        }
        .accessibilityHidden(true)
    }

    private func shade(_ name: String, tone: Double) -> GraphicsContext.Shading {
        monochrome ? .color(.white.opacity(tone)) : .color(Self.color(name))
    }

    private func point(_ origin: CGPoint, _ angle: Double, _ length: Double, side: Double) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: origin.x + side * sin(radians) * length, y: origin.y + cos(radians) * length)
    }

    private func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    /// A limb as a faceted band between two joints.
    private func limb(_ from: CGPoint, _ to: CGPoint, width: Double) -> Path {
        let dx = to.x - from.x, dy = to.y - from.y
        let length = max(0.001, sqrt(dx * dx + dy * dy))
        let nx = -dy / length * width / 2, ny = dx / length * width / 2
        return polygon([CGPoint(x: from.x + nx, y: from.y + ny), CGPoint(x: to.x + nx * 0.8, y: to.y + ny * 0.8),
                        CGPoint(x: to.x - nx * 0.8, y: to.y - ny * 0.8), CGPoint(x: from.x - nx, y: from.y - ny)])
    }

    private func octagon(center: CGPoint, width: Double, height: Double) -> Path {
        polygon((0..<8).map { index in
            let angle = (Double(index) + 0.5) * .pi / 4
            return CGPoint(x: center.x + cos(angle) * width / 2, y: center.y + sin(angle) * height / 2)
        })
    }

    private func draw(in context: inout GraphicsContext) {
        let pose = pose
        let lift = pose.lift
        let skin = shade(appearance.skin, tone: 0.95)
        let hair = shade(appearance.hair, tone: 0.55)
        let cloth = shade(appearance.clothes, tone: 0.72)
        let trousers = shade("trousers", tone: 0.5)
        let shoes = shade("shoes", tone: 0.38)

        // Legs.
        let hips = (CGPoint(x: 44, y: 86 + lift), CGPoint(x: 56, y: 86 + lift))
        for (hip, angle, side) in [(hips.0, pose.leftLeg, -1.0), (hips.1, pose.rightLeg, 1.0)] {
            let knee = point(hip, angle, 21, side: side)
            let foot = point(knee, pose.shins ?? angle * 0.4, 21, side: side)
            context.fill(limb(hip, knee, width: 10), with: trousers)
            context.fill(limb(knee, foot, width: 8.5), with: trousers)
            context.fill(polygon([CGPoint(x: foot.x - 5, y: foot.y - 3), CGPoint(x: foot.x + 5 * side + side * 2, y: foot.y - 2),
                                  CGPoint(x: foot.x + 5 * side + side * 2, y: foot.y + 3), CGPoint(x: foot.x - 5, y: foot.y + 3)]),
                         with: shoes)
        }

        // Torso with a belt.
        context.fill(polygon([CGPoint(x: 35, y: 46 + lift), CGPoint(x: 65, y: 46 + lift), CGPoint(x: 61, y: 88 + lift),
                              CGPoint(x: 39, y: 88 + lift)]), with: cloth)
        context.fill(Path(CGRect(x: 38.5, y: 78 + lift, width: 23, height: 4)), with: shoes)

        // Arms, drawn after the torso so raised and crossing arms sit in front.
        let shoulders = (CGPoint(x: 36, y: 49 + lift), CGPoint(x: 64, y: 49 + lift))
        var hands: [CGPoint] = []
        for (shoulder, angles, side) in [(shoulders.0, pose.leftArm, -1.0), (shoulders.1, pose.rightArm, 1.0)] {
            let elbow = point(shoulder, angles.0, 19, side: side)
            let hand = point(elbow, angles.1, 17, side: side)
            context.fill(limb(shoulder, elbow, width: 9), with: cloth)
            context.fill(limb(elbow, hand, width: 7.5), with: cloth)
            context.fill(octagon(center: hand, width: 7, height: 7), with: skin)
            hands.append(hand)
        }

        // Head, tilted for some emotes.
        var head = context
        let neck = CGPoint(x: 50, y: 44 + lift)
        head.translateBy(x: neck.x, y: neck.y)
        head.rotate(by: .degrees(pose.tilt))
        head.translateBy(x: -neck.x, y: -neck.y)
        let face = CGPoint(x: 50, y: 30 + lift)
        if appearance.hairstyle == "Long" {
            head.fill(polygon([CGPoint(x: 36, y: 24 + lift), CGPoint(x: 64, y: 24 + lift), CGPoint(x: 66, y: 52 + lift),
                               CGPoint(x: 34, y: 52 + lift)]), with: hair)
        }
        if appearance.hairstyle == "Ponytail" {
            head.fill(polygon([CGPoint(x: 60, y: 22 + lift), CGPoint(x: 70, y: 26 + lift), CGPoint(x: 68, y: 44 + lift),
                               CGPoint(x: 62, y: 40 + lift)]), with: hair)
        }
        head.fill(octagon(center: face, width: 28, height: 30), with: skin)
        if appearance.hairstyle != "Bald" {
            head.fill(polygon([CGPoint(x: 35, y: 30 + lift), CGPoint(x: 37, y: 19 + lift), CGPoint(x: 44, y: 14 + lift),
                               CGPoint(x: 56, y: 14 + lift), CGPoint(x: 63, y: 19 + lift), CGPoint(x: 65, y: 30 + lift),
                               CGPoint(x: 61, y: 23 + lift), CGPoint(x: 39, y: 23 + lift)]), with: hair)
        }
        if appearance.hairstyle == "Tuft" {
            head.fill(polygon([CGPoint(x: 46, y: 15 + lift), CGPoint(x: 52, y: 6 + lift), CGPoint(x: 56, y: 15 + lift)]), with: hair)
        }
        if let beard = appearance.beard, !beard.isEmpty {
            let full = beard == "Full beard"
            let goatee = beard == "Goatee"
            head.fill(polygon(full
                ? [CGPoint(x: 37, y: 33 + lift), CGPoint(x: 63, y: 33 + lift), CGPoint(x: 58, y: 46 + lift), CGPoint(x: 42, y: 46 + lift)]
                : goatee
                ? [CGPoint(x: 46, y: 39 + lift), CGPoint(x: 54, y: 39 + lift), CGPoint(x: 52, y: 46 + lift), CGPoint(x: 48, y: 46 + lift)]
                : [CGPoint(x: 43, y: 36 + lift), CGPoint(x: 57, y: 36 + lift), CGPoint(x: 55, y: 39 + lift), CGPoint(x: 45, y: 39 + lift)]),
                      with: hair)
        }
        // Eyes are cut out of the face, so they read in a single tint too.
        var eyes = head
        eyes.blendMode = monochrome ? .destinationOut : .normal
        let eyeShade: GraphicsContext.Shading = monochrome ? .color(.black) : .color(Color(white: 0.12))
        for x in [44.0, 56.0] {
            let rect = pose.eyesClosed
                ? CGRect(x: x - 2.5, y: 30 + lift, width: 5, height: 1.5)
                : CGRect(x: x - 1.6, y: 28 + lift, width: 3.2, height: 4)
            eyes.fill(Path(rect), with: eyeShade)
        }
        if emote == .cheer || emote == .flex || emote == .wave || emote == .rest {
            eyes.fill(polygon([CGPoint(x: 45, y: 36 + lift), CGPoint(x: 55, y: 36 + lift), CGPoint(x: 50, y: 40 + lift)]), with: eyeShade)
        }

        // Props and effects.
        let accent: GraphicsContext.Shading = monochrome ? .color(.white) : .color(Color(red: 0.95, green: 0.78, blue: 0.3))
        switch emote {
        case .study where hands.count == 2:
            let center = CGPoint(x: (hands[0].x + hands[1].x) / 2, y: hands[0].y - 4)
            context.fill(polygon([CGPoint(x: center.x - 15, y: center.y - 8), CGPoint(x: center.x, y: center.y - 6),
                                  CGPoint(x: center.x + 15, y: center.y - 8), CGPoint(x: center.x + 15, y: center.y + 6),
                                  CGPoint(x: center.x, y: center.y + 8), CGPoint(x: center.x - 15, y: center.y + 6)]),
                         with: shade("leather", tone: 0.85))
        case .sleep:
            for (index, size) in [7.0, 10, 13].enumerated() {
                let origin = CGPoint(x: 66 + Double(index) * 9, y: 26 - Double(index) * 11)
                context.stroke(Path { path in
                    path.addLines([origin, CGPoint(x: origin.x + size, y: origin.y),
                                   CGPoint(x: origin.x, y: origin.y + size), CGPoint(x: origin.x + size, y: origin.y + size)])
                }, with: accent, lineWidth: 2)
            }
        case .cheer:
            for star in [CGPoint(x: 14, y: 22), CGPoint(x: 86, y: 18), CGPoint(x: 90, y: 50)] {
                context.fill(polygon([CGPoint(x: star.x, y: star.y - 6), CGPoint(x: star.x + 2, y: star.y - 2),
                                      CGPoint(x: star.x + 6, y: star.y), CGPoint(x: star.x + 2, y: star.y + 2),
                                      CGPoint(x: star.x, y: star.y + 6), CGPoint(x: star.x - 2, y: star.y + 2),
                                      CGPoint(x: star.x - 6, y: star.y), CGPoint(x: star.x - 2, y: star.y - 2)]), with: accent)
            }
        case .wave where hands.count == 2:
            let hand = hands[1]
            for radius in [9.0, 14] {
                context.stroke(Path { path in
                    path.addArc(center: hand, radius: radius, startAngle: .degrees(-70), endAngle: .degrees(10), clockwise: false)
                }, with: accent, lineWidth: 1.8)
            }
        case .rest where hands.count == 2:
            let mug = hands[1]
            context.fill(Path(CGRect(x: mug.x - 4, y: mug.y - 9, width: 8, height: 9)), with: shade("white", tone: 0.9))
            for offset in [-2.0, 2] {
                context.stroke(Path { path in
                    path.move(to: CGPoint(x: mug.x + offset, y: mug.y - 11))
                    path.addCurve(to: CGPoint(x: mug.x + offset, y: mug.y - 21),
                                  control1: CGPoint(x: mug.x + offset + 3, y: mug.y - 14),
                                  control2: CGPoint(x: mug.x + offset - 3, y: mug.y - 18))
                }, with: accent, lineWidth: 1.4)
            }
        case .think:
            for (index, radius) in [2.0, 3, 4.5].enumerated() {
                context.fill(octagon(center: CGPoint(x: 70 + Double(index) * 7, y: 22 - Double(index) * 7),
                                     width: radius * 2, height: radius * 2), with: accent)
            }
        default:
            break
        }
    }

    static func color(_ name: String) -> Color {
        let rgb: (Double, Double, Double)
        switch name {
        case "paper": rgb = (0.90, 0.76, 0.62)
        case "honey": rgb = (0.76, 0.55, 0.38)
        case "olive": rgb = (0.64, 0.48, 0.33)
        case "umber": rgb = (0.48, 0.32, 0.23)
        case "ebony": rgb = (0.30, 0.20, 0.15)
        case "night": rgb = (0.13, 0.11, 0.12)
        case "brown": rgb = (0.38, 0.25, 0.16)
        case "auburn", "red": rgb = (0.56, 0.22, 0.14)
        case "gold": rgb = (0.78, 0.62, 0.30)
        case "white": rgb = (0.84, 0.83, 0.78)
        case "green": rgb = (0.30, 0.44, 0.24)
        case "blue": rgb = (0.25, 0.35, 0.55)
        case "purple": rgb = (0.40, 0.28, 0.50)
        case "trousers": rgb = (0.34, 0.27, 0.20)
        case "shoes": rgb = (0.24, 0.17, 0.12)
        case "leather": rgb = (0.46, 0.31, 0.18)
        default: rgb = (0.5, 0.5, 0.5)
        }
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
}
