import SwiftUI

enum PortraitPose: String, CaseIterable, Identifiable {
    case idle, walking, celebrating, studying, sleeping, eating, leveling, weakened, reviving
    var id: Self { self }
}

func pigment(_ name: String) -> Color {
    switch name {
    case "paper": Color(red: 1, green: 0.83, blue: 0.66)
    case "honey": Color(red: 0.83, green: 0.57, blue: 0.37)
    case "umber": Color(red: 0.52, green: 0.31, blue: 0.24)
    case "night": Color(red: 0.17, green: 0.13, blue: 0.23)
    case "red": Color(red: 0.87, green: 0.35, blue: 0.30)
    case "gold": Color(red: 1, green: 0.72, blue: 0.27)
    case "blue": Color(red: 0.37, green: 0.67, blue: 0.94)
    case "purple": Color(red: 0.64, green: 0.47, blue: 0.92)
    case "brown": Color(red: 0.54, green: 0.34, blue: 0.27)
    default: Color(red: 0.37, green: 0.73, blue: 0.54)
    }
}

struct PixelPortrait: View {
    let appearance: Appearance
    let gear: [GearSlot: Gear]
    let pose: PortraitPose
    var petStage = 1
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("rpg.animations") private var animations = true
    private var reduceMotion: Bool { systemReduceMotion || !animations }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.20, paused: reduceMotion)) { context in
            Canvas { graphics, size in
                let scale = max(1, floor(min(size.width / 40, size.height / 28)))
                let left = (size.width - scale * 40) / 2
                let top = (size.height - scale * 28) / 2
                let frame = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate * 5) % 4
                func rect(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: Color) {
                    let rectangle = CGRect(x: left + CGFloat(x) * scale, y: top + CGFloat(y) * scale,
                                           width: CGFloat(width) * scale, height: CGFloat(height) * scale)
                    graphics.fill(Path(rectangle), with: .color(color))
                }
                let ink = pigment("night")
                let sky = gear[.background].map { pigment($0.color) } ?? pigment("blue")
                rect(0, 0, 40, 28, ink)
                rect(0, 0, 40, 18, sky.opacity(0.40))
                rect(0, 18, 40, 10, pigment("green").opacity(0.30))
                rect(30, 3, 4, 4, pigment("gold").opacity(0.80))
                for x in [2, 7, 29, 36] {
                    rect(x, 20 + x % 3, 2, 1, sky.opacity(0.55))
                    rect(x + 1, 24, 1, 1, pigment("green"))
                }
                rect(10, 24, 20, 2, ink.opacity(0.66))
                let raised = pose == .celebrating || pose == .leveling || pose == .reviving
                let low = pose == .sleeping || pose == .weakened
                let bob = low ? 2 : raised ? -(frame % 2) : frame == 2 ? 1 : 0
                let walk = pose == .walking ? frame % 2 : 0
                let shell = gear[.chest].map { pigment($0.color) } ?? pigment(appearance.clothes)
                let hair = pigment(appearance.hair)
                let skin = pigment(appearance.skin)
                if let cape = gear[.cape] {
                    rect(12, 11 + bob, 14, 12, ink)
                    rect(13, 12 + bob, 12, 10, pigment(cape.color))
                }
                rect(16, 4 + bob, 8, 9, ink)
                rect(15, 6 + bob, 10, 5, ink)
                rect(17, 5 + bob, 6, 7, skin)
                rect(16, 5 + bob, 8, 2, hair)
                rect(16, 6 + bob, 2, 4, hair)
                if appearance.hairstyle == "Long" { rect(23, 6 + bob, 2, 6, hair) }
                if appearance.hairstyle == "Tuft" { rect(19, 3 + bob, 3, 3, hair) }
                if let helmet = gear[.helmet] {
                    rect(16, 4 + bob, 8, 3, pigment(helmet.color))
                    rect(15, 6 + bob, 10, 1, ink)
                }
                if pose != .sleeping && frame != 3 {
                    rect(18, 8 + bob, 1, 1, ink)
                    rect(21, 8 + bob, 1, 1, ink)
                } else {
                    rect(18, 9 + bob, 4, 1, ink.opacity(0.7))
                }
                rect(17, 12 + bob, 6, 1, skin)
                rect(15, 13 + bob, 10, 7, ink)
                rect(16, 13 + bob, 8, 6, shell)
                rect(19, 14 + bob, 2, 3, pigment(appearance.role.color))
                rect(16, 18 + bob, 8, 1, pigment("brown"))
                let arm = raised ? 11 + bob : 15 + bob
                rect(13, arm, 3, 4, shell)
                rect(24, arm, 3, 4, shell)
                let gloves = gear[.gloves].map { pigment($0.color) } ?? skin
                rect(13, arm + (raised ? 0 : 3), 2, 2, gloves)
                rect(25, arm + (raised ? 0 : 3), 2, 2, gloves)
                let trousers = gear[.legs].map { pigment($0.color) } ?? pigment("blue").opacity(0.75)
                let boots = gear[.boots].map { pigment($0.color) } ?? ink
                rect(16 - walk, 19 + bob, 3, 4, trousers)
                rect(21 + walk, 19 + bob, 3, 4, trousers)
                rect(15 - walk, 22 + bob, 4, 2, boots)
                rect(21 + walk, 22 + bob, 4, 2, boots)
                if let shield = gear[.shield] {
                    rect(10, 14 + bob, 5, 6, ink)
                    rect(11, 15 + bob, 3, 4, pigment(shield.color))
                }
                if let blade = gear[.weapon] {
                    rect(28, arm - 3, 2, 8, pigment(blade.color))
                    rect(27, arm + 3, 4, 1, pigment("gold"))
                }
                if let accessory = gear[.accessory] { rect(22, 14 + bob, 1, 2, pigment(accessory.color)) }
                if let pet = gear[.pet] {
                    let grow = max(0, min(3, petStage - 1))
                    let height = (pet.id == "moth" ? 18 - frame % 2 : 21) - grow / 2
                    rect(32 - grow, height, 4 + grow, 3 + grow / 2, pigment(pet.color))
                    rect(36, height - 1, 2, 3, pigment(pet.color))
                    rect(36, height, 1, 1, ink)
                    if petStage >= 3 { rect(31 - grow, height - 1, 1, 2, pigment(pet.color).opacity(0.7)) }
                    if petStage >= 4 && frame % 2 == 0 { rect(38, height - 3, 1, 1, pigment("gold")) }
                }
                if pose == .studying {
                    rect(17, 16 + bob, 6, 3, pigment("paper"))
                    rect(20, 16 + bob, 1, 3, pigment("brown"))
                }
                if pose == .eating { rect(23, 10 + bob, 3, 2, pigment("gold")) }
                if pose == .sleeping { rect(25, 4 - frame % 2, 2, 2, sky) }
                if raised {
                    rect(10, 6 + frame % 2, 2, 2, pigment("gold"))
                    rect(28, 9 - frame % 2, 2, 2, pigment("gold"))
                }
            }
        }
        .aspectRatio(40.0 / 28.0, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 14))
        .accessibilityLabel("Pixel character, \(pose.rawValue)")
    }
}

struct BossPortrait: View {
    let look: BossLook
    let won: Bool
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("rpg.animations") private var animations = true
    private var reduceMotion: Bool { systemReduceMotion || !animations }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: reduceMotion)) { context in
            Canvas { graphics, size in
                let scale = min(size.width / 24, size.height / 16)
                let left = (size.width - 24 * scale) / 2
                let top = (size.height - 16 * scale) / 2
                let bob = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate * 4) % 2
                func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Color) {
                    let box = CGRect(x: left + CGFloat(x) * scale, y: top + CGFloat(y) * scale,
                                     width: CGFloat(w) * scale, height: CGFloat(h) * scale)
                    graphics.fill(Path(box), with: .color(color))
                }
                let tone = pigment(look == .guardian ? "purple" : look == .wisp ? "blue" : "brown")
                rect(0, 0, 24, 16, pigment("night"))
                rect(4, 13, 16, 1, tone.opacity(0.50))
                rect(7, 5 + bob, 10, 7, tone)
                rect(9, 3 + bob, 6, 3, tone)
                rect(5, 7 + bob, 2, 4, tone.opacity(0.75))
                rect(17, 7 + bob, 2, 4, tone.opacity(0.75))
                if look == .guardian {
                    rect(7, 3 + bob, 2, 3, tone)
                    rect(15, 3 + bob, 2, 3, tone)
                } else if look == .golem {
                    rect(7, 11 + bob, 4, 2, tone)
                    rect(13, 11 + bob, 4, 2, tone)
                } else {
                    rect(10, 12 + bob, 4, 1, tone.opacity(0.56))
                    rect(11, 13 + bob, 2, 1, tone.opacity(0.34))
                }
                rect(9, 7 + bob, 2, 1, pigment(won ? "green" : "gold"))
                rect(13, 7 + bob, 2, 1, pigment(won ? "green" : "gold"))
                if won {
                    rect(4, 4 + bob, 2, 2, pigment("gold"))
                    rect(19, 3 + bob, 2, 2, pigment("gold"))
                }
            }
        }
        .aspectRatio(24.0 / 16.0, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityLabel(won ? "Defeated boss" : "\(look.rawValue.capitalized) boss")
    }
}
