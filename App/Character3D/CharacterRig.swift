import RealityKit
import UIKit

enum CharacterMotion: String, CaseIterable, Identifiable {
    case idle, walk, attack, levelUp, study, rest
    var id: Self { self }

    var title: String {
        switch self {
        case .idle: "Idle"
        case .walk: "Walk"
        case .attack: "Attack"
        case .levelUp: "Level up"
        case .study: "Study"
        case .rest: "Rest"
        }
    }

    init(_ pose: PortraitPose) {
        switch pose {
        case .walking: self = .walk
        case .celebrating, .leveling, .reviving: self = .levelUp
        case .studying: self = .study
        case .sleeping, .weakened: self = .rest
        case .idle, .eating: self = .idle
        }
    }
}

/// Maps each equippable item to the geometry it uses on the character.
enum EquipmentStyle {
    static func style(_ item: Gear) -> String {
        if let style = item.style { return style }
        switch item.id {
        case "ironblade": return "sword"
        case "reedcap": return "cap"
        case "sunmail": return "platebody"
        case "masterrobe": return "robeTop"
        case "oathshield": return "kiteShield"
        case "moonward": return "roundShield"
        case "blossom-crown", "harvest-crown": return "crown"
        case "sun-hat": return "wideHat"
        case "frost-hood": return "hood"
        case "pin": return "amulet"
        default: break
        }
        if item.id.hasPrefix("laurel-") { return "laurel" }
        switch item.slot {
        case .helmet: return "cap"
        case .chest: return "tunic"
        case .legs: return "trousers"
        case .shield: return "kiteShield"
        case .weapon: return "sword"
        default: return item.slot.rawValue
        }
    }

    /// Higher rarities add trims, ridges and plumes so later gear reads as more impressive.
    static func tier(_ item: Gear) -> Int {
        switch item.rarity {
        case .common: 0
        case .uncommon: 1
        case .rare: 2
        case .epic: 3
        case .legendary: 4
        case .mythic: 5
        }
    }
}

/// An original low-poly humanoid built from angular parts on a simple joint hierarchy.
@MainActor
final class CharacterRig {
    typealias T = LowPoly.Triangle
    let root = Entity()
    private let body = Entity()
    private let hips = Entity()
    private let torso = Entity()
    private let head = Entity()
    private let shoulderL = Entity(), shoulderR = Entity()
    private let elbowL = Entity(), elbowR = Entity()
    private let handL = Entity(), handR = Entity()
    private let hipL = Entity(), hipR = Entity()
    private let kneeL = Entity(), kneeR = Entity()
    private var pet: PetRig?
    private var eyes: [Entity] = []
    private var irises: [Entity] = []
    private var brows: [(joint: Entity, side: Float)] = []
    private var mouth: Entity?
    private var mouthCorners: [Entity] = []
    private var hasWeapon = false
    private var hasShield = false

    static let height: Float = 1.8

    static func build(appearance: Appearance, gear: [GearSlot: Gear], petID: String? = nil, petStage: Int = 1) -> CharacterRig {
        let rig = CharacterRig()
        rig.assemble(appearance: appearance, gear: gear)
        if let petID { rig.addPet(petID, stage: petStage) }
        return rig
    }

    private func assemble(appearance: Appearance, gear: [GearSlot: Gear]) {
        root.name = "character"
        root.addChild(body)
        body.addChild(hips)
        hips.position = [0, 0.92, 0]
        hips.addChild(torso)
        torso.addChild(head)
        head.position = [0, 0.56, 0]
        for (shoulder, elbow, hand, side) in [(shoulderL, elbowL, handL, Float(-1)), (shoulderR, elbowR, handR, Float(1))] {
            torso.addChild(shoulder)
            shoulder.position = [0.25 * side, 0.46, 0]
            shoulder.addChild(elbow)
            elbow.position = [0, -0.30, 0]
            elbow.addChild(hand)
            hand.position = [0, -0.27, 0]
        }
        for (hip, knee, side) in [(hipL, kneeL, Float(-1)), (hipR, kneeR, Float(1))] {
            hips.addChild(hip)
            hip.position = [0.095 * side, -0.02, 0]
            hip.addChild(knee)
            knee.position = [0, -0.44, 0]
        }

        let skin = Palette.color(appearance.skin)
        let shirt = appearance.clothes
        let chestItem = gear[.chest]
        let legItem = gear[.legs]
        let chestStyle = chestItem.map(EquipmentStyle.style) ?? "tunic"
        let chestColor = chestItem?.color ?? shirt
        let legStyle = legItem.map(EquipmentStyle.style) ?? "trousers"
        let legColor = legItem?.color ?? "trousers"

        // Torso, neck and belt.
        torso.addChild(LowPoly.part("neck", Self.roundBlock(0.48, 0.58, size: [0.1, 0.1]), color: skin))
        addChest(style: chestStyle, color: chestColor, tier: chestItem.map(EquipmentStyle.tier) ?? 0)
        let pelvisColor = legStyle == "robeBottom" ? legColor : (legStyle == "trousers" ? legColor : "belt")
        torso.addChild(LowPoly.part("pelvis", Self.round(-0.10, 0.08, bottom: [0.31, 0.19], top: [0.30, 0.18]),
                                    color: Palette.color(pelvisColor), metal: Palette.isMetal(pelvisColor)))
        torso.addChild(LowPoly.part("belt", Self.roundBlock(0.05, 0.10, size: [0.315, 0.195]), color: Palette.color("belt")))

        // Head, face and hair.
        head.addChild(LowPoly.part("head", Self.round(0, 0.27, bottom: [0.16, 0.18], top: [0.21, 0.23],
                                                       topShift: [0, -0.01]), color: skin))
        head.addChild(LowPoly.part("nose", LowPoly.box(0.09, 0.15, bottom: [0.04, 0.05], top: [0.025, 0.02],
                                                       at: [0, 0, 0.1], topShift: [0, -0.01]), color: skin))
        let helmet = gear[.helmet]
        let helmetStyle = helmet.map(EquipmentStyle.style)
        let covered = ["fullHelm", "coif", "hood", "wizardHat"].contains(helmetStyle ?? "")
        addFace(appearance, ears: !covered && appearance.hairstyle != "Long")
        if !covered { addHair(appearance) }
        if helmetStyle != "fullHelm" { addBeard(appearance) }
        if let helmet { addHelmet(helmet) }
        if let accessory = gear[.accessory] {
            if EquipmentStyle.style(accessory) == "laurel" && helmet == nil {
                addLaurel(accessory.color)
            } else {
                torso.addChild(LowPoly.part("amulet", LowPoly.box(0.36, 0.42, bottom: [0.03, 0.02], top: [0.05, 0.02],
                                                                  at: [0, 0, 0.125]), color: Palette.color(accessory.color),
                                            metal: true))
            }
        }

        // Arms.
        let sleeveColor = chestStyle == "tunic" ? shirt : chestColor
        let sleeveMetal = Palette.isMetal(sleeveColor)
        for (shoulder, elbow) in [(shoulderL, elbowL), (shoulderR, elbowR)] {
            shoulder.addChild(LowPoly.part("upperArm", Self.round(-0.30, 0.03, bottom: [0.105, 0.115], top: [0.135, 0.145]),
                                           color: Palette.color(sleeveColor), metal: sleeveMetal))
            let forearmColor = chestStyle == "platebody" || chestStyle == "robeTop" ? sleeveColor : nil
            let forearmTriangles = chestStyle == "robeTop"
                ? Self.round(-0.27, 0, bottom: [0.14, 0.15], top: [0.11, 0.12])
                : Self.round(-0.27, 0, bottom: [0.085, 0.095], top: [0.105, 0.115])
            elbow.addChild(LowPoly.part("forearm", forearmTriangles,
                                        color: forearmColor.map(Palette.color) ?? skin, metal: forearmColor.map(Palette.isMetal) ?? false))
            if chestStyle == "platebody" {
                shoulder.addChild(LowPoly.part("pauldron", Self.round(-0.08, 0.07, bottom: [0.15, 0.15], top: [0.12, 0.12]),
                                               color: Palette.highlight(chestColor), metal: true))
            }
        }
        addHands(skin: skin, gloves: gear[.gloves])
        if let gloves = gear[.gloves] { addGloves(gloves) }

        // Legs and feet.
        addLegs(style: legStyle, color: legColor, tier: legItem.map(EquipmentStyle.tier) ?? 0)
        let boots = gear[.boots]
        let shoe = boots?.color ?? "shoes"
        for knee in [kneeL, kneeR] {
            // A darker sole, a shoe that narrows toward the ankle and a rounded toe cap.
            knee.addChild(LowPoly.part("sole", LowPoly.block(-0.46, -0.443, size: [0.118, 0.258], at: [0, 0, 0.046]),
                                       color: Palette.color("belt")))
            knee.addChild(LowPoly.part("foot", LowPoly.box(-0.443, -0.385, bottom: [0.112, 0.245], top: [0.098, 0.15],
                                                           at: [0, 0, 0.045], topShift: [0, -0.042]), color: Palette.color(shoe)))
            knee.addChild(LowPoly.part("toe", LowPoly.lying(0.1, 0.172, back: [0.114, 0.064], front: [0.088, 0.044],
                                                            at: [0, -0.424, 0]), color: Palette.shade(shoe)))
            if let boots {
                knee.addChild(LowPoly.part("bootShaft", Self.roundBlock(-0.42, -0.26, size: [0.125, 0.135]),
                                           color: Palette.color(boots.color)))
                knee.addChild(LowPoly.part("bootCuff", Self.roundBlock(-0.285, -0.245, size: [0.145, 0.155]),
                                           color: EquipmentStyle.tier(boots) >= 3 ? Palette.color("trim") : Palette.highlight(boots.color),
                                           metal: EquipmentStyle.tier(boots) >= 3))
            }
        }

        if let cape = gear[.cape] { addCape(cape) }
        let bow = gear[.weapon].map(EquipmentStyle.style) == "bow"
        if let shield = gear[.shield], !bow { addShield(shield) }
        if let weapon = gear[.weapon] { addWeapon(weapon) }
    }

    /// Rounds a box-sized part into a faceted oval of about the same footprint.
    private static func round(_ y0: Float, _ y1: Float, bottom: SIMD2<Float>, top: SIMD2<Float>,
                              at center: LowPoly.Point = .zero, topShift: SIMD2<Float> = .zero) -> [T] {
        LowPoly.oval(y0, y1, bottom: bottom * 0.54, top: top * 0.54, at: center, topShift: topShift)
    }

    private static func roundBlock(_ y0: Float, _ y1: Float, size: SIMD2<Float>, at center: LowPoly.Point = .zero) -> [T] {
        Self.round(y0, y1, bottom: size, top: size, at: center)
    }

    // MARK: Body clothing and armor

    private func addChest(style: String, color: String, tier: Int) {
        let base = Palette.color(color)
        switch style {
        case "platebody":
            torso.addChild(LowPoly.part("chest", Self.round(0.06, 0.51, bottom: [0.31, 0.2], top: [0.45, 0.24]),
                                        color: base, metal: true))
            torso.addChild(LowPoly.part("ridge", LowPoly.box(0.12, 0.46, bottom: [0.05, 0.02], top: [0.07, 0.02],
                                                             at: [0, 0, 0.115]), color: Palette.highlight(color), metal: true))
            if tier >= 3 {
                torso.addChild(LowPoly.part("trim", Self.roundBlock(0.47, 0.51, size: [0.46, 0.25]), color: Palette.color("trim"), metal: true))
            }
        case "leatherBody":
            torso.addChild(LowPoly.part("chest", Self.round(0.06, 0.5, bottom: [0.3, 0.19], top: [0.43, 0.225]), color: base))
            torso.addChild(LowPoly.part("collar", Self.roundBlock(0.44, 0.5, size: [0.2, 0.2]), color: Palette.shade(color)))
            torso.addChild(LowPoly.part("strap", LowPoly.box(0.1, 0.48, bottom: [0.05, 0.21], top: [0.05, 0.235],
                                                             at: [0.05, 0, 0], topShift: [-0.12, 0]), color: Palette.color("belt")))
        case "robeTop":
            torso.addChild(LowPoly.part("chest", Self.round(-0.14, 0.5, bottom: [0.36, 0.22], top: [0.43, 0.23]), color: base))
            torso.addChild(LowPoly.part("trim", Self.roundBlock(-0.14, 0.5, size: [0.05, 0.235]),
                                        color: tier >= 3 ? Palette.color("trim") : Palette.highlight(color), metal: tier >= 3))
        default:
            torso.addChild(LowPoly.part("chest", Self.round(0.06, 0.5, bottom: [0.29, 0.18], top: [0.42, 0.22]), color: base))
            torso.addChild(LowPoly.part("collar", Self.round(0.46, 0.5, bottom: [0.16, 0.06], top: [0.18, 0.06],
                                                              at: [0, 0, 0.09]), color: Palette.shade(color)))
        }
    }

    private func addLegs(style: String, color: String, tier: Int) {
        let base = Palette.color(color)
        let metal = Palette.isMetal(color)
        for (hip, knee) in [(hipL, kneeL), (hipR, kneeR)] {
            switch style {
            case "platelegs":
                hip.addChild(LowPoly.part("thigh", Self.round(-0.45, 0.02, bottom: [0.13, 0.14], top: [0.17, 0.18]), color: base, metal: true))
                knee.addChild(LowPoly.part("shin", Self.round(-0.40, 0.02, bottom: [0.12, 0.13], top: [0.135, 0.145]), color: base, metal: true))
                knee.addChild(LowPoly.part("kneeGuard", LowPoly.block(-0.04, 0.05, size: [0.1, 0.05]).map { tri in
                    (tri.0 + [0, 0, 0.07], tri.1 + [0, 0, 0.07], tri.2 + [0, 0, 0.07])
                }, color: Palette.highlight(color), metal: true))
            case "chaps":
                hip.addChild(LowPoly.part("thigh", Self.round(-0.44, 0.02, bottom: [0.125, 0.135], top: [0.16, 0.17]), color: base))
                knee.addChild(LowPoly.part("shin", Self.round(-0.40, 0, bottom: [0.11, 0.12], top: [0.125, 0.135]),
                                           color: Palette.shade(color)))
            case "robeBottom":
                knee.addChild(LowPoly.part("shin", Self.round(-0.40, 0, bottom: [0.1, 0.11], top: [0.115, 0.125]),
                                           color: Palette.color("trousers")))
            default:
                hip.addChild(LowPoly.part("thigh", Self.round(-0.44, 0.02, bottom: [0.12, 0.13], top: [0.155, 0.165]), color: base, metal: metal))
                knee.addChild(LowPoly.part("shin", Self.round(-0.40, 0, bottom: [0.105, 0.115], top: [0.12, 0.13]), color: base, metal: metal))
            }
        }
        if style == "robeBottom" {
            hips.addChild(LowPoly.part("skirt", Self.round(-0.86, 0.06, bottom: [0.44, 0.34], top: [0.32, 0.2]), color: base))
            if tier >= 3 {
                hips.addChild(LowPoly.part("hem", Self.roundBlock(-0.86, -0.8, size: [0.45, 0.35]), color: Palette.color("trim"), metal: true))
            }
        }
    }

    // MARK: Head

    private func addHair(_ appearance: Appearance) {
        let hair = Palette.color(appearance.hair)
        switch appearance.hairstyle {
        case "Bald":
            return
        case "Long":
            head.addChild(LowPoly.part("hair", Self.round(0.17, 0.31, bottom: [0.225, 0.245], top: [0.2, 0.22], at: [0, 0, -0.008]), color: hair))
            head.addChild(LowPoly.part("hairBack", Self.round(-0.2, 0.25, bottom: [0.25, 0.08], top: [0.225, 0.08], at: [0, 0, -0.1]), color: hair))
        case "Tuft":
            head.addChild(LowPoly.part("hair", Self.round(0.2, 0.29, bottom: [0.22, 0.24], top: [0.18, 0.2], at: [0, 0, -0.008]), color: hair))
            head.addChild(LowPoly.part("tuft", LowPoly.box(0.28, 0.38, bottom: [0.08, 0.1], top: [0.0, 0.0], at: [0, 0, 0.02], topShift: [0.02, 0.04]), color: hair))
        case "Ponytail":
            head.addChild(LowPoly.part("hair", Self.round(0.17, 0.3, bottom: [0.225, 0.245], top: [0.2, 0.22], at: [0, 0, -0.008]), color: hair))
            head.addChild(LowPoly.part("tail", Self.round(-0.12, 0.2, bottom: [0.04, 0.04], top: [0.07, 0.07], at: [0, 0, -0.14]), color: hair))
        default:
            head.addChild(LowPoly.part("hair", Self.round(0.19, 0.3, bottom: [0.222, 0.242], top: [0.2, 0.22], at: [0, 0, -0.008]), color: hair))
            head.addChild(LowPoly.part("hairBack", Self.round(0.06, 0.2, bottom: [0.22, 0.06], top: [0.222, 0.07], at: [0, 0, -0.095]), color: hair))
        }
    }

    /// Eyes with whites, irises and a glint that blink, brows that move, a mouth with corners for expressions,
    /// a chin and ears. The joints are kept so animate(time:) can change the expression.
    private func addFace(_ appearance: Appearance, ears: Bool) {
        let skin = Palette.color(appearance.skin)
        let hair = Palette.color(appearance.hair)
        head.addChild(LowPoly.part("chin", LowPoly.box(-0.004, 0.045, bottom: [0.058, 0.04], top: [0.07, 0.04], at: [0, 0, 0.074]),
                                   color: skin))
        for side: Float in [-1, 1] {
            let eye = LowPoly.joint("eyeJoint", at: [0.046 * side, 0.158, 0.103])
            eye.addChild(LowPoly.part("eyeWhite", LowPoly.block(-0.013, 0.013, size: [0.04, 0.008]), color: Palette.color("white")))
            let iris = LowPoly.joint("irisJoint", at: [-0.003 * side, 0, 0.004])
            iris.addChild(LowPoly.part("eye", LowPoly.block(-0.011, 0.011, size: [0.019, 0.006]), color: Palette.color("night")))
            iris.addChild(LowPoly.part("glint", LowPoly.block(0.003, 0.008, size: [0.006, 0.004], at: [0.004, 0, 0.004]),
                                       color: .white))
            eye.addChild(iris)
            head.addChild(eye)
            eyes.append(eye)
            irises.append(iris)

            let brow = LowPoly.joint("browJoint", at: [0.047 * side, 0.19, 0.105])
            brow.addChild(LowPoly.part("brows", LowPoly.box(-0.006, 0.006, bottom: [0.052, 0.012], top: [0.046, 0.012]), color: hair))
            head.addChild(brow)
            brows.append((brow, side))

            if ears {
                head.addChild(LowPoly.part("ear", LowPoly.box(0.1, 0.18, bottom: [0.02, 0.05], top: [0.03, 0.04],
                                                              at: [0.096 * side, 0, -0.008]), color: skin))
            }
        }
        let lips = UIColor(red: 0.42, green: 0.18, blue: 0.15, alpha: 1)
        let mouth = LowPoly.joint("mouthJoint", at: [0, 0.064, 0.096])
        mouth.addChild(LowPoly.part("mouth", LowPoly.block(-0.0045, 0.0045, size: [0.034, 0.008]), color: lips))
        for side: Float in [-1, 1] {
            let corner = LowPoly.joint("mouthCornerJoint", at: [0.02 * side, 0, 0])
            corner.addChild(LowPoly.part("mouthCorner", LowPoly.block(-0.0035, 0.0035, size: [0.012, 0.008]), color: lips))
            mouth.addChild(corner)
            mouthCorners.append(corner)
        }
        head.addChild(mouth)
        self.mouth = mouth
    }

    private func addHands(skin: UIColor, gloves: Gear?) {
        let color = gloves.map { Palette.color($0.color) } ?? skin
        for (hand, side) in [(handL, Float(-1)), (handR, Float(1))] {
            // A palm, a slightly curled block of fingers and a thumb that points forward and in toward the body.
            hand.addChild(LowPoly.part(gloves == nil ? "hand" : "glove",
                                       Self.round(-0.075, 0, bottom: [0.078, 0.052], top: [0.08, 0.066]), color: color))
            hand.addChild(LowPoly.part("fingers", LowPoly.box(-0.128, -0.07, bottom: [0.058, 0.034], top: [0.072, 0.046],
                                                              at: [0, 0, 0.006], topShift: [0, -0.004]), color: color))
            hand.addChild(LowPoly.part("thumb", LowPoly.box(-0.092, -0.03, bottom: [0.02, 0.02], top: [0.026, 0.026],
                                                            at: [-0.012 * side, 0, 0.03], topShift: [0.004 * side, -0.01]),
                                       color: color))
        }
    }

    private func addBeard(_ appearance: Appearance) {
        let hair = Palette.color(appearance.hair)
        switch appearance.beard ?? "None" {
        case "Moustache":
            head.addChild(LowPoly.part("moustache", LowPoly.block(0.075, 0.095, size: [0.09, 0.02], at: [0, 0, 0.1]), color: hair))
        case "Goatee":
            head.addChild(LowPoly.part("goatee", LowPoly.box(-0.04, 0.06, bottom: [0.04, 0.04], top: [0.06, 0.05], at: [0, 0, 0.08]), color: hair))
            head.addChild(LowPoly.part("moustache", LowPoly.block(0.075, 0.095, size: [0.09, 0.02], at: [0, 0, 0.1]), color: hair))
        case "Full beard":
            head.addChild(LowPoly.part("beard", LowPoly.box(-0.06, 0.12, bottom: [0.1, 0.08], top: [0.19, 0.12], at: [0, 0, 0.055]), color: hair))
            head.addChild(LowPoly.part("moustache", LowPoly.block(0.075, 0.1, size: [0.1, 0.025], at: [0, 0, 0.1]), color: hair))
        default:
            return
        }
    }

    private func addHelmet(_ item: Gear) {
        let color = item.color
        let base = Palette.color(color)
        let metal = Palette.isMetal(color)
        let tier = EquipmentStyle.tier(item)
        switch EquipmentStyle.style(item) {
        case "fullHelm":
            head.addChild(LowPoly.part("helm", Self.round(-0.015, 0.31, bottom: [0.2, 0.22], top: [0.235, 0.255]), color: base, metal: true))
            head.addChild(LowPoly.part("visor", LowPoly.block(0.145, 0.175, size: [0.17, 0.02], at: [0, 0, 0.125]), color: Palette.color("night")))
            head.addChild(LowPoly.part("crest", LowPoly.box(0.29, 0.34, bottom: [0.03, 0.22], top: [0.02, 0.18]), color: Palette.highlight(color), metal: true))
            if tier >= 3 {
                head.addChild(LowPoly.part("plume", LowPoly.box(0.33, 0.5, bottom: [0.03, 0.16], top: [0.01, 0.06], topShift: [0, -0.1]),
                                           color: Palette.color(tier >= 5 ? "trim" : "plume")))
            }
        case "coif":
            head.addChild(LowPoly.part("coif", Self.round(0.19, 0.31, bottom: [0.235, 0.255], top: [0.2, 0.22], at: [0, 0, -0.008]), color: base))
            head.addChild(LowPoly.part("coifBack", LowPoly.box(-0.06, 0.22, bottom: [0.25, 0.1], top: [0.24, 0.1], at: [0, 0, -0.085]), color: base))
            for side: Float in [-1, 1] {
                head.addChild(LowPoly.part("coifSide", LowPoly.box(-0.06, 0.22, bottom: [0.035, 0.2], top: [0.035, 0.2], at: [0.112 * side, 0, 0]), color: base))
            }
            head.addChild(LowPoly.part("coifNeck", Self.round(-0.09, 0.0, bottom: [0.3, 0.28], top: [0.24, 0.24]), color: Palette.shade(color)))
        case "hood":
            head.addChild(LowPoly.part("hood", Self.round(0.17, 0.35, bottom: [0.25, 0.26], top: [0.12, 0.16], at: [0, 0, -0.02], topShift: [0, -0.05]), color: base))
            head.addChild(LowPoly.part("hoodBack", LowPoly.box(-0.08, 0.22, bottom: [0.27, 0.1], top: [0.25, 0.1], at: [0, 0, -0.09]), color: base))
            for side: Float in [-1, 1] {
                head.addChild(LowPoly.part("hoodSide", LowPoly.box(-0.08, 0.22, bottom: [0.04, 0.22], top: [0.04, 0.21], at: [0.12 * side, 0, 0]), color: base))
            }
        case "wizardHat":
            head.addChild(LowPoly.part("brim", LowPoly.prism(sides: 8, 0.24, 0.265, bottomRadius: 0.21, topRadius: 0.2), color: base))
            head.addChild(LowPoly.part("cone", LowPoly.prism(sides: 6, 0.265, 0.6, bottomRadius: 0.12, topRadius: 0.0, at: [0, 0, -0.03]),
                                       color: base))
            if tier >= 3 {
                head.addChild(LowPoly.part("band", LowPoly.prism(sides: 6, 0.265, 0.3, bottomRadius: 0.125, topRadius: 0.115),
                                           color: Palette.color("trim"), metal: true))
            }
        case "crown":
            head.addChild(LowPoly.part("crownBand", LowPoly.prism(sides: 8, 0.25, 0.3, bottomRadius: 0.13, topRadius: 0.135), color: base, metal: metal))
            for index in 0..<4 {
                let angle = Float(index) * .pi / 2 + .pi / 4
                head.addChild(LowPoly.part("crownPoint", LowPoly.box(0.3, 0.36, bottom: [0.04, 0.03], top: [0, 0],
                                                                     at: [cos(angle) * 0.12, 0, sin(angle) * 0.12]), color: base, metal: metal))
            }
        case "wideHat":
            head.addChild(LowPoly.part("brim", LowPoly.prism(sides: 10, 0.24, 0.26, bottomRadius: 0.3, topRadius: 0.29), color: base))
            head.addChild(LowPoly.part("crown", LowPoly.prism(sides: 8, 0.26, 0.36, bottomRadius: 0.13, topRadius: 0.11), color: base))
            head.addChild(LowPoly.part("band", LowPoly.prism(sides: 8, 0.26, 0.29, bottomRadius: 0.135, topRadius: 0.13), color: Palette.color("red")))
        default:
            head.addChild(LowPoly.part("cap", Self.round(0.2, 0.32, bottom: [0.235, 0.255], top: [0.19, 0.21], at: [0, 0, -0.005]), color: base, metal: metal))
            head.addChild(LowPoly.part("capPeak", LowPoly.box(0.2, 0.225, bottom: [0.2, 0.08], top: [0.2, 0.06], at: [0, 0, 0.14]), color: Palette.shade(color)))
        }
    }

    private func addLaurel(_ color: String) {
        for index in 0..<10 {
            let angle = Float(index) / 10 * 2 * .pi
            head.addChild(LowPoly.part("leaf", LowPoly.box(0.22, 0.27, bottom: [0.035, 0.02], top: [0.0, 0.0],
                                                           at: [cos(angle) * 0.125, 0, sin(angle) * 0.125]),
                                       color: Palette.color(color), metal: Palette.isMetal(color)))
        }
    }

    // MARK: Hands, cape, shield and weapons

    private func addGloves(_ item: Gear) {
        let color = item.color
        let vambrace = EquipmentStyle.style(item) == "vambraces"
        for elbow in [elbowL, elbowR] {
            elbow.addChild(LowPoly.part(vambrace ? "vambrace" : "cuff",
                                        LowPoly.box(-0.27, vambrace ? -0.06 : -0.2, bottom: [0.105, 0.115], top: [0.11, 0.12]),
                                        color: Palette.shade(color)))
        }
    }

    private func addCape(_ item: Gear) {
        let cape = Entity()
        cape.position = [0, 0.5, -0.13]
        cape.orientation = simd_quatf(angle: 0.1, axis: [1, 0, 0])
        cape.addChild(LowPoly.part("cape", LowPoly.box(-1.05, 0, bottom: [0.52, 0.025], top: [0.38, 0.025]),
                                   color: Palette.color(item.color), metal: false))
        if EquipmentStyle.tier(item) >= 4 {
            cape.addChild(LowPoly.part("capeTrim", LowPoly.box(-1.05, -0.98, bottom: [0.525, 0.03], top: [0.52, 0.03]),
                                       color: Palette.color("trim"), metal: true))
        }
        torso.addChild(cape)
    }

    private func addShield(_ item: Gear) {
        hasShield = true
        let shield = Entity()
        shield.position = [-0.075, -0.16, 0.02]
        shield.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        let color = item.color
        let tier = EquipmentStyle.tier(item)
        if EquipmentStyle.style(item) == "roundShield" {
            let disc = LowPoly.prism(sides: 8, -0.02, 0.02, bottomRadius: 0.2, topRadius: 0.2, rotation: .pi / 8)
            shield.addChild(LowPoly.part("shield", disc.map { rotateX($0) }, color: Palette.color(color), metal: Palette.isMetal(color)))
            shield.addChild(LowPoly.part("boss", LowPoly.prism(sides: 6, 0.02, 0.06, bottomRadius: 0.06, topRadius: 0.03).map { rotateX($0) },
                                         color: Palette.highlight(color), metal: true))
        } else {
            shield.addChild(LowPoly.part("shield", LowPoly.box(-0.26, 0.2, bottom: [0.06, 0.035], top: [0.3, 0.035]),
                                         color: Palette.color(color), metal: Palette.isMetal(color)))
            shield.addChild(LowPoly.part("emblem", LowPoly.box(-0.12, 0.12, bottom: [0.03, 0.04], top: [0.12, 0.04]),
                                         color: tier >= 3 ? Palette.color("trim") : Palette.highlight(color), metal: true))
        }
        elbowL.addChild(shield)
    }

    private func rotateX(_ triangle: T) -> T {
        let rotation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        return (rotation.act(triangle.0), rotation.act(triangle.1), rotation.act(triangle.2))
    }

    private func addWeapon(_ item: Gear) {
        hasWeapon = true
        let color = item.color
        let tier = EquipmentStyle.tier(item)
        let weapon = Entity()
        switch EquipmentStyle.style(item) {
        case "staff":
            weapon.position = [0, -0.06, 0]
            weapon.addChild(LowPoly.part("shaft", LowPoly.block(-0.75, 0.85, size: [0.035, 0.035]), color: Palette.color("wood")))
            weapon.addChild(LowPoly.part("orb", LowPoly.prism(sides: 4, 0.85, 1.0, bottomRadius: 0.07, topRadius: 0) +
                                            LowPoly.prism(sides: 4, 0.85, 0.78, bottomRadius: 0.07, topRadius: 0),
                                         color: Palette.highlight(color)))
            if tier >= 3 {
                weapon.addChild(LowPoly.part("prongs", LowPoly.box(0.8, 0.9, bottom: [0.03, 0.14], top: [0.12, 0.16]),
                                             color: Palette.color("trim"), metal: true))
            }
            handR.addChild(weapon)
        case "bow":
            weapon.position = [0, -0.06, 0.02]
            let wood = Palette.color(color == "leather" ? "wood" : color)
            weapon.addChild(LowPoly.part("grip", LowPoly.block(-0.08, 0.08, size: [0.04, 0.05]), color: Palette.color("belt")))
            weapon.addChild(LowPoly.part("upperLimb", LowPoly.box(0.08, 0.55, bottom: [0.035, 0.045], top: [0.02, 0.025], topShift: [0, -0.12]),
                                         color: wood))
            weapon.addChild(LowPoly.part("lowerLimb", LowPoly.box(-0.55, -0.08, bottom: [0.02, 0.025], top: [0.035, 0.045], at: [0, 0, -0.12],
                                                                  topShift: [0, 0.12]), color: wood))
            weapon.addChild(LowPoly.part("string", LowPoly.block(-0.55, 0.55, size: [0.006, 0.006], at: [0, 0, -0.125]),
                                         color: Palette.color("white")))
            handL.addChild(weapon)
        default:
            weapon.orientation = simd_quatf(angle: .pi / 2 - 0.25, axis: [1, 0, 0])
            weapon.position = [0, -0.06, 0]
            weapon.addChild(LowPoly.part("grip", LowPoly.block(-0.1, 0.04, size: [0.03, 0.03]), color: Palette.color("belt")))
            weapon.addChild(LowPoly.part("guard", LowPoly.block(0.04, 0.07, size: [0.18, 0.04]),
                                         color: tier >= 3 ? Palette.color("trim") : Palette.shade(color), metal: true))
            weapon.addChild(LowPoly.part("blade", LowPoly.box(0.07, 0.72, bottom: [0.06, 0.015], top: [0.045, 0.012]),
                                         color: Palette.color(color), metal: true))
            weapon.addChild(LowPoly.part("tip", LowPoly.box(0.72, 0.82, bottom: [0.045, 0.012], top: [0, 0]),
                                         color: Palette.color(color), metal: true))
            handR.addChild(weapon)
        }
    }

    // MARK: Pet

    private func addPet(_ id: String, stage: Int) {
        let pet = PetRig.build(id, stage: stage)
        // Pets are modelled at their natural size; scale them to sit beside the character.
        pet.root.position = [0.62, 0, 0.18]
        pet.root.orientation = simd_quatf(angle: -0.5, axis: [0, 1, 0])
        root.addChild(pet.root)
        self.pet = pet
    }

    // MARK: Animation

    private func pitch(_ angle: Float) -> simd_quatf { simd_quatf(angle: -angle, axis: [1, 0, 0]) }
    private func roll(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: [0, 0, 1]) }

    /// Poses the joints for a moment in time. Positive pitch swings a limb forward.
    func animate(time t: Float, motion: CharacterMotion, yaw: Float) {
        var spin: Float = 0
        var lift: Float = 0
        var torsoPitch: Float = 0, headPitch: Float = 0
        var armL: Float = 0, armR: Float = 0, spreadL: Float = 0.07, spreadR: Float = 0.07
        var bendL: Float = hasShield ? 0.5 : 0.12, bendR: Float = hasWeapon ? 0.35 : 0.12
        var legL: Float = 0, legR: Float = 0, kneeBendL: Float = 0, kneeBendR: Float = 0
        let breathe = sin(t * 1.7)
        // Expression: blink about every four seconds, smile from -1 (frown) to 1, mouth opening, brow lift and frown.
        let blink = t.truncatingRemainder(dividingBy: 3.9)
        var eyeOpen: Float = blink > 3.76 ? 0.12 : 1
        var smile: Float = 0.25, mouthOpen: Float = 1, browLift: Float = 0, browFrown: Float = 0, gaze: Float = 0

        switch motion {
        case .idle:
            torsoPitch = 0.015 * breathe
            armL = 0.04 * sin(t * 1.1)
            armR = -0.04 * sin(t * 1.1)
            headPitch = 0.03 * sin(t * 0.6)
        case .walk:
            let phase = t * 5.2
            legL = 0.42 * sin(phase)
            legR = -legL
            kneeBendL = max(0, -sin(phase)) * 0.7
            kneeBendR = max(0, sin(phase)) * 0.7
            armL = hasShield ? 0.1 : -0.35 * sin(phase)
            armR = 0.35 * sin(phase)
            lift = 0.025 * abs(cos(phase))
            torsoPitch = 0.05
        case .attack:
            let cycle = t.truncatingRemainder(dividingBy: 1.4) / 1.4
            let windUp = cycle < 0.45 ? cycle / 0.45 : max(0, 1 - (cycle - 0.45) / 0.15)
            armR = 2.4 * windUp - 0.4 * (1 - windUp)
            bendR = 0.9 * windUp + 0.1
            torsoPitch = 0.12 * (1 - windUp)
            legL = 0.3
            legR = -0.15
            kneeBendL = 0.2
            armL = hasShield ? 0.4 : 0.2
            smile = -0.4
            mouthOpen = 1 + 1.4 * (1 - windUp)
            browFrown = 0.3
        case .levelUp:
            let cycle = t.truncatingRemainder(dividingBy: 2.4)
            let jump = cycle < 1 ? sin(cycle * .pi) : 0
            lift = 0.22 * jump
            spin = cycle < 1 ? cycle * 2 * .pi : 0
            spreadL = 2.5 * (cycle < 1.6 ? 1 : max(0, 1 - (cycle - 1.6) / 0.4))
            spreadR = spreadL
            kneeBendL = 0.3 * jump
            kneeBendR = 0.3 * jump
            smile = 1
            mouthOpen = 2.2
            browLift = 0.007
        case .study:
            headPitch = 0.3
            armL = 0.55
            armR = 0.55
            bendL = 1.1
            bendR = 1.1
            torsoPitch = 0.06 + 0.01 * breathe
            gaze = -0.004
            smile = 0
            browFrown = 0.12
        case .rest:
            torsoPitch = 0.16
            headPitch = 0.4 + 0.02 * breathe
            spreadL = 0.03
            spreadR = 0.03
            kneeBendL = 0.05
            kneeBendR = 0.05
            eyeOpen = 0.12
            smile = 0.15
        }

        root.orientation = simd_quatf(angle: yaw + spin, axis: [0, 1, 0])
        body.position = [0, lift, 0]
        torso.orientation = simd_quatf(angle: torsoPitch, axis: [1, 0, 0])
        head.orientation = simd_quatf(angle: headPitch, axis: [1, 0, 0])
        shoulderL.orientation = roll(-spreadL) * pitch(armL)
        shoulderR.orientation = roll(spreadR) * pitch(armR)
        elbowL.orientation = pitch(bendL)
        elbowR.orientation = pitch(bendR)
        hipL.orientation = pitch(legL)
        hipR.orientation = pitch(legR)
        kneeL.orientation = pitch(-kneeBendL)
        kneeR.orientation = pitch(-kneeBendR)
        for eye in eyes { eye.scale = [1, eyeOpen, 1] }
        for iris in irises { iris.position.y = gaze }
        mouth?.scale = [1, mouthOpen, 1]
        for corner in mouthCorners { corner.position.y = 0.0055 * smile }
        for (joint, side) in brows {
            joint.position.y = 0.19 + browLift
            joint.orientation = roll(side * browFrown)
        }
        pet?.animate(time: t, resting: motion == .rest)
    }
}
