import RealityKit
import UIKit

/// Colors for pets and bosses that the shared palette doesn't cover.
enum CreatureColor {
    static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1)
    }

    static let foxFur = rgb(0.80, 0.42, 0.18)
    static let auroraFur = rgb(0.93, 0.83, 0.62)
    static let ember = rgb(1.0, 0.48, 0.16)
    static let auroraTeal = rgb(0.30, 0.90, 0.80)
    static let auroraViolet = rgb(0.62, 0.42, 0.95)
    static let seed = rgb(0.66, 0.52, 0.30)
    static let sprout = rgb(0.42, 0.66, 0.30)
    static let leaf = rgb(0.30, 0.56, 0.24)
    static let petal = rgb(0.92, 0.52, 0.64)
    static let bark = rgb(0.42, 0.30, 0.20)
    static let moss = rgb(0.36, 0.52, 0.22)
    static let grub = rgb(0.90, 0.86, 0.70)
    static let lantern = rgb(1.0, 0.80, 0.36)
    static let honeyWing = rgb(0.86, 0.64, 0.30)
    static let moonWing = rgb(0.78, 0.84, 0.92)
    static let nightWing = rgb(0.16, 0.18, 0.40)
    static let star = rgb(1.0, 0.94, 0.70)
    static let eyeGlow = rgb(1.0, 0.80, 0.30)
}

/// An original low-poly companion for each pet species, with a different model for each of its four stages.
@MainActor
final class PetRig {
    typealias T = LowPoly.Triangle
    typealias P = LowPoly.Point

    let root = Entity()
    let species: String
    let stage: Int
    private let body = LowPoly.joint("petBodyJoint")
    private var head: Entity?
    private var tail: Entity?
    private var wings: [(joint: Entity, side: Float)] = []
    private var sway: [(joint: Entity, side: Float, rest: Float)] = []
    private var segments: [Entity] = []
    private var orbit: Entity?
    private var hoverHeight: Float = 0

    private init(species: String, stage: Int) {
        self.species = species
        self.stage = stage
    }

    static func build(_ id: String, stage: Int) -> PetRig {
        let level = max(1, min(4, stage))
        let species = ["fox", "moth", "sprout"].contains(id) ? id : "sprout"
        let rig = PetRig(species: species, stage: level)
        rig.root.name = "pet"
        rig.root.addChild(rig.body)
        switch species {
        case "fox": rig.buildFox()
        case "moth": rig.buildMoth()
        default: rig.buildSprout()
        }
        rig.animate(time: 0, resting: false)
        return rig
    }

    private func add(_ name: String, _ triangles: [T], _ color: UIColor, to parent: Entity? = nil,
                     metal: Bool = false, glowing: Bool = false) {
        (parent ?? body).addChild(LowPoly.part(name, triangles, color: color, metal: metal, glowing: glowing))
    }

    /// Two dark eyes with a glint, facing +z from `center`.
    private func addEyes(to parent: Entity, at center: P, spacing: Float, size: Float, color: UIColor? = nil) {
        for side: Float in [-1, 1] {
            let spot = center + [spacing * side, 0, 0]
            add("petEye", LowPoly.block(spot.y - size / 2, spot.y + size / 2, size: [size * 0.8, size * 0.5],
                                        at: [spot.x, 0, spot.z]), color ?? Palette.color("night"), to: parent,
                glowing: color != nil)
            if color == nil {
                add("petGlint", LowPoly.block(spot.y + size * 0.1, spot.y + size * 0.35, size: [size * 0.3, size * 0.3],
                                              at: [spot.x + size * 0.15, 0, spot.z + size * 0.25]), .white, to: parent)
            }
        }
    }

    /// Small glowing gems that circle the pet at its final stage.
    private func addOrbit(height: Float, radius: Float, color: UIColor, count: Int = 3) {
        let ring = LowPoly.joint("petOrbit", at: [0, height, 0])
        for index in 0..<count {
            let angle = Float(index) / Float(count) * 2 * .pi
            add("sparkle", LowPoly.gem(radius: 0.022, height: 0.06, at: [cos(angle) * radius, 0, sin(angle) * radius]),
                color, to: ring, glowing: true)
        }
        body.addChild(ring)
        orbit = ring
    }

    // MARK: Fox: Pocket Kit, Trail Fox, Ember Fox, Aurora Fox

    private func buildFox() {
        let grown = Float(stage - 1)
        root.scale = .init(repeating: 0.8 + 0.12 * grown)
        let fur = stage == 4 ? CreatureColor.auroraFur : CreatureColor.foxFur
        let cream = Palette.color("white")
        let dark = Palette.color("night")
        let length: Float = stage == 1 ? 0.7 : 1
        let half = 0.15 * length
        let legHeight: Float = stage == 1 ? 0.1 : 0.13

        let torso = legHeight + 0.07
        add("petBody", LowPoly.lying(-half, half, back: [0.15, 0.13], front: [0.16, 0.15], at: [0, torso, 0]), fur)
        add("petChest", LowPoly.lying(half - 0.06, half + 0.02, back: [0.1, 0.09], front: [0.08, 0.08],
                                      at: [0, torso - 0.02, 0]), cream)
        for side: Float in [-1, 1] {
            for z in [half - 0.04, -half + 0.04] {
                add("leg", LowPoly.block(0.035, legHeight + 0.04, size: [0.035, 0.04], at: [0.045 * side, 0, z]), fur)
                add("paw", LowPoly.block(0, 0.045, size: [0.042, 0.052], at: [0.045 * side, 0, z + 0.006]), dark)
            }
        }

        // A kit has an oversized head and ears; later stages grow into them.
        let headJoint = LowPoly.joint("petHeadJoint", at: [0, torso + 0.08, half + 0.03])
        headJoint.scale = .init(repeating: stage == 1 ? 1.25 : 1)
        add("petHead", LowPoly.lying(-0.065, 0.06, back: [0.14, 0.13], front: [0.13, 0.12]), fur, to: headJoint)
        add("cheeks", LowPoly.lying(-0.01, 0.07, back: [0.12, 0.06], front: [0.1, 0.05], at: [0, -0.035, 0]), cream, to: headJoint)
        add("snout", LowPoly.lying(0.04, 0.13, back: [0.07, 0.06], front: [0.024, 0.024], at: [0, -0.022, 0]), cream, to: headJoint)
        add("nose", LowPoly.block(-0.03, -0.012, size: [0.02, 0.016], at: [0, 0, 0.13]), dark, to: headJoint)
        addEyes(to: headJoint, at: [0, 0.02, 0.062], spacing: 0.04, size: 0.02)
        let earHeight: Float = stage == 1 ? 0.13 : 0.11
        for side: Float in [-1, 1] {
            add("ear", LowPoly.box(0.035, earHeight, bottom: [0.05, 0.022], top: [0, 0], at: [0.042 * side, 0, -0.012]),
                fur, to: headJoint)
            add("earInner", LowPoly.box(0.045, earHeight - 0.025, bottom: [0.028, 0.006], top: [0, 0],
                                        at: [0.042 * side, 0, 0.0]), dark, to: headJoint)
        }
        body.addChild(headJoint)
        head = headJoint

        if stage >= 2 {
            let scarf = stage >= 3 ? Palette.color("trim") : Palette.color("blue")
            add("bandana", LowPoly.lying(half - 0.005, half + 0.045, back: [0.16, 0.15], front: [0.15, 0.14],
                                         at: [0, torso + 0.035, 0]), scarf, metal: stage >= 3)
            add("bandanaKnot", LowPoly.box(torso - 0.02, torso + 0.04, bottom: [0.0, 0.01], top: [0.05, 0.012],
                                           at: [0, 0, half + 0.05]), scarf)
        }

        let tailJoint = LowPoly.joint("petTailJoint", at: [0, torso + 0.02, -half])
        let tailLength: Float = [0.7, 1, 1.15, 1.3][stage - 1]
        let tip: UIColor = stage == 3 ? CreatureColor.ember : stage == 4 ? CreatureColor.auroraTeal : cream
        add("tail", LowPoly.lying(-0.13 * tailLength, 0, back: [0.11, 0.11], front: [0.07, 0.07]), fur, to: tailJoint)
        add("tailTip", LowPoly.lying(-0.23 * tailLength, -0.13 * tailLength, back: [0.02, 0.02], front: [0.11, 0.11]),
            tip, to: tailJoint, glowing: stage >= 3)
        body.addChild(tailJoint)
        tail = tailJoint

        if stage == 3 {
            for (index, z) in [-0.06, 0.0, 0.06].enumerated() {
                add("emberFleck", LowPoly.gem(radius: 0.014, height: 0.03 + 0.008 * Float(index),
                                              at: [0, torso + 0.075, Float(z) * length]), CreatureColor.ember, glowing: true)
            }
        }
        if stage == 4 {
            for (side, color) in [(Float(-1), CreatureColor.auroraTeal), (Float(1), CreatureColor.auroraViolet)] {
                add("auroraStripe", LowPoly.lying(-half + 0.02, half - 0.02, back: [0.012, 0.01], front: [0.012, 0.01],
                                                  at: [0.03 * side, torso + 0.07, 0]), color, glowing: true)
            }
            addOrbit(height: torso + 0.22, radius: 0.24, color: CreatureColor.star)
        }
    }

    // MARK: Sprout: Seedling Sprout, Leafling, Bloomkin, Grove Warden

    private func buildSprout() {
        let grown = Float(stage - 1)
        root.scale = .init(repeating: 0.85 + 0.15 * grown)
        let skin: UIColor = switch stage {
        case 1: CreatureColor.seed
        case 4: CreatureColor.bark
        default: CreatureColor.sprout
        }
        let height: Float = stage == 1 ? 0.2 : 0.26
        let width: Float = stage == 1 ? 0.16 : 0.19

        add("petBody", LowPoly.oval(sides: 8, 0.02, height * 0.5, bottom: [width * 0.32, width * 0.32],
                                    top: [width / 2, width / 2]), skin)
        add("petHead", LowPoly.oval(sides: 8, height * 0.5, height, bottom: [width / 2, width / 2],
                                    top: [width * 0.18, width * 0.18]), skin)
        for side: Float in [-1, 1] {
            add("foot", LowPoly.block(0, 0.03, size: [0.04, 0.055], at: [0.04 * side, 0, 0.01]),
                stage == 4 ? Palette.color("earth") : CreatureColor.leaf)
        }
        addEyes(to: body, at: [0, height * 0.55, width * 0.45], spacing: width * 0.2, size: 0.024,
                color: stage == 4 ? CreatureColor.eyeGlow : nil)
        if stage <= 3 {
            add("smile", LowPoly.block(height * 0.4, height * 0.4 + 0.008, size: [0.026, 0.006],
                                       at: [0, 0, width * 0.47]), Palette.color("night"))
        }

        // The crown at the top: a stem with leaves, a ring of petals, or a leafy canopy.
        let crown = LowPoly.joint("petHeadJoint", at: [0, height - 0.01, 0])
        body.addChild(crown)
        head = crown
        let stem: Float = stage == 1 ? 0.06 : 0.04
        add("stem", LowPoly.block(0, stem, size: [0.016, 0.016]), CreatureColor.leaf, to: crown)
        let leafCount = stage == 1 ? 2 : stage == 4 ? 5 : 3
        let leafLength: Float = stage == 1 ? 0.07 : stage == 4 ? 0.12 : 0.1
        for index in 0..<leafCount {
            let angle = Float(index) / Float(leafCount) * 2 * .pi + 0.3
            let joint = LowPoly.joint("leafJoint", at: [0, stem, 0])
            joint.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
            let blade = LowPoly.joint("leafBlade")
            blade.orientation = simd_quatf(angle: 0.55, axis: [0, 0, 1])
            add("leaf", LowPoly.leaf(length: leafLength, width: leafLength * 0.55), CreatureColor.leaf, to: blade)
            joint.addChild(blade)
            crown.addChild(joint)
            sway.append((blade, index.isMultiple(of: 2) ? 1 : -1, 0.55))
        }
        if stage >= 3 {
            for index in 0..<5 {
                let angle = Float(index) / 5 * 2 * .pi
                let joint = LowPoly.joint("petalJoint", at: [0, stem + 0.012, 0])
                joint.orientation = simd_quatf(angle: angle, axis: [0, 1, 0]) * simd_quatf(angle: 0.3, axis: [0, 0, 1])
                add("petal", LowPoly.leaf(length: 0.085, width: 0.065, thickness: 0.012), CreatureColor.petal, to: joint)
                crown.addChild(joint)
            }
            add("bloom", LowPoly.gem(sides: 5, radius: 0.03, height: 0.05, at: [0, stem + 0.02, 0]), Palette.color("trim"),
                to: crown, glowing: stage == 4)
        }
        if stage >= 2 {
            // Leaf arms that wave.
            for side: Float in [-1, 1] {
                let joint = LowPoly.joint("armJoint", at: [width * 0.45 * side, height * 0.4, 0])
                joint.orientation = simd_quatf(angle: side > 0 ? -0.5 : .pi + 0.5, axis: [0, 0, 1])
                add("leafArm", LowPoly.leaf(length: stage == 4 ? 0.12 : 0.1, width: 0.06, thickness: 0.012), CreatureColor.leaf, to: joint)
                body.addChild(joint)
                sway.append((joint, side, side > 0 ? -0.5 : .pi + 0.5))
            }
        }
        if stage == 4 {
            add("mossCollar", LowPoly.oval(sides: 8, height * 0.46, height * 0.56, bottom: [width * 0.53, width * 0.53],
                                           top: [width * 0.45, width * 0.45]), CreatureColor.moss)
            for index in 0..<3 {
                let angle = Float(index) / 3 * 2 * .pi + 0.5
                add("canopy", LowPoly.gem(sides: 5, radius: 0.06, height: 0.08,
                                          at: [cos(angle) * 0.07, height + 0.09, sin(angle) * 0.07]), CreatureColor.leaf)
                add("blossom", LowPoly.gem(sides: 4, radius: 0.016, height: 0.03,
                                           at: [cos(angle) * 0.1, height + 0.12, sin(angle) * 0.1]), CreatureColor.petal)
            }
            addOrbit(height: height * 0.7, radius: 0.22, color: CreatureColor.lantern)
        }
    }

    // MARK: Moth: Glow Grub, Lantern Moth, Moonwing, Starlight Monarch

    private func buildMoth() {
        if stage == 1 {
            buildGrub()
            return
        }
        hoverHeight = 0.5
        root.scale = .init(repeating: 0.9 + 0.1 * Float(stage - 2))
        let fuzz: UIColor = stage == 4 ? CreatureColor.nightWing : CreatureColor.grub
        add("petBody", LowPoly.lying(-0.035, 0.035, back: [0.065, 0.065], front: [0.06, 0.06]), fuzz)
        add("abdomen", LowPoly.lying(-0.13, -0.03, back: [0.02, 0.02], front: [0.06, 0.06]), CreatureColor.lantern,
            glowing: true)
        let headJoint = LowPoly.joint("petHeadJoint", at: [0, 0.005, 0.05])
        add("petHead", LowPoly.lying(-0.02, 0.035, back: [0.055, 0.05], front: [0.04, 0.038]), fuzz, to: headJoint)
        addEyes(to: headJoint, at: [0, 0.008, 0.028], spacing: 0.018, size: 0.018)
        for side: Float in [-1, 1] {
            let antenna = LowPoly.joint("antennaJoint", at: [0.012 * side, 0.02, 0.02])
            antenna.orientation = simd_quatf(angle: 0.6, axis: [1, 0, 0]) * simd_quatf(angle: -0.3 * side, axis: [0, 0, 1])
            add("antenna", LowPoly.block(0, 0.08, size: [0.005, 0.005]), Palette.color("night"), to: antenna)
            add("antennaTip", LowPoly.gem(radius: 0.012, height: 0.024, at: [0, 0.085, 0]),
                stage == 4 ? CreatureColor.star : Palette.color("night"), to: antenna, glowing: stage == 4)
            if stage >= 3 {
                // Feathered antennae from Moonwing on.
                for height: Float in [0.03, 0.055] {
                    add("antennaPlume", LowPoly.box(height, height + 0.02, bottom: [0.04, 0.004], top: [0.016, 0.004]),
                        stage == 4 ? Palette.color("trim") : CreatureColor.moonWing, to: antenna)
                }
            }
            headJoint.addChild(antenna)
        }
        body.addChild(headJoint)
        head = headJoint

        let wingColor: UIColor = switch stage {
        case 2: CreatureColor.honeyWing
        case 3: CreatureColor.moonWing
        default: CreatureColor.nightWing
        }
        let span: Float = [1, 1, 1.3, 1.6][stage - 1]
        let upper: [SIMD2<Float>] = [[0, 0.02], [0.16, 0.09], [0.22, 0.02], [0.14, -0.04], [0.02, -0.03]]
        let lower: [SIMD2<Float>] = [[0, -0.02], [0.12, -0.06], [0.13, -0.14], [0.04, -0.1]]
        for side: Float in [-1, 1] {
            let joint = LowPoly.joint("wingJoint", at: [0.02 * side, 0.01, 0])
            let mirror = { (points: [SIMD2<Float>]) in points.map { SIMD2<Float>($0.x * side * span, $0.y * span) } }
            add("wing", LowPoly.plate(mirror(upper)), wingColor, to: joint)
            add("wing", LowPoly.plate(mirror(lower), at: [0, -0.002, 0]), wingColor, to: joint)
            let spot: UIColor = stage == 4 ? Palette.color("trim") : stage == 3 ? Palette.color("blue") : Palette.color("umber")
            add("wingSpot", LowPoly.prism(sides: 6, 0.004, 0.008, bottomRadius: 0.022 * span, topRadius: 0.022 * span,
                                          at: [0.13 * side * span, 0, 0.025 * span]), spot, to: joint, glowing: stage == 4)
            add("wingSpot", LowPoly.prism(sides: 6, 0.002, 0.006, bottomRadius: 0.016 * span, topRadius: 0.016 * span,
                                          at: [0.085 * side * span, 0, -0.085 * span]), spot, to: joint, glowing: stage == 4)
            if stage == 4 {
                for (x, z) in [(0.19, 0.03), (0.06, 0.06), (0.1, -0.12)] {
                    add("star", LowPoly.gem(radius: 0.008, height: 0.016, at: [Float(x) * side * span, 0.008, Float(z) * span]),
                        CreatureColor.star, to: joint, glowing: true)
                }
            }
            body.addChild(joint)
            wings.append((joint, side))
        }
        if stage == 4 { addOrbit(height: 0.02, radius: 0.36, color: CreatureColor.star, count: 4) }
    }

    private func buildGrub() {
        let count = 5
        for index in 0..<count {
            let joint = LowPoly.joint("segmentJoint", at: [0, 0, 0.09 - Float(index) * 0.045])
            let radius: Float = 0.055 - Float(index) * 0.006
            let last = index == count - 1
            add(index == 0 ? "petBody" : "segment",
                LowPoly.lying(-0.028, 0.028, back: [radius * 2, radius * 1.8], front: [radius * 2, radius * 1.8],
                              at: [0, radius * 0.9, 0]),
                last ? CreatureColor.lantern : CreatureColor.grub, to: joint, glowing: last)
            body.addChild(joint)
            segments.append(joint)
        }
        let headJoint = LowPoly.joint("petHeadJoint", at: [0, 0.05, 0.13])
        add("petHead", LowPoly.lying(-0.02, 0.035, back: [0.1, 0.09], front: [0.08, 0.075]), CreatureColor.grub, to: headJoint)
        addEyes(to: headJoint, at: [0, 0.01, 0.032], spacing: 0.02, size: 0.018)
        for side: Float in [-1, 1] {
            add("antenna", LowPoly.box(0.03, 0.07, bottom: [0.006, 0.006], top: [0.004, 0.004], at: [0.018 * side, 0, 0.01],
                                       topShift: [0.012 * side, 0.02]), Palette.color("umber"), to: headJoint)
        }
        body.addChild(headJoint)
        head = headJoint
    }

    // MARK: Animation

    /// Poses the pet for a moment in time. Resting pets settle and move less.
    func animate(time t: Float, resting: Bool) {
        let calm: Float = resting ? 0.25 : 1
        body.position.y = hoverHeight > 0
            ? (resting ? hoverHeight * 0.6 : hoverHeight) + 0.025 * sin(t * 2.2)
            : 0.012 * max(0, sin(t * 3)) * calm
        if let tail {
            let wag = sin(t * 3.2) * 0.35 * calm
            tail.orientation = simd_quatf(angle: wag, axis: [0, 1, 0]) * simd_quatf(angle: resting ? 0.15 : 0.5, axis: [1, 0, 0])
        }
        if let head {
            let nod = resting && species == "fox" ? 0.35 : 0.06 * sin(t * 0.9)
            head.orientation = simd_quatf(angle: nod, axis: [1, 0, 0]) * simd_quatf(angle: 0.12 * sin(t * 0.5) * calm, axis: [0, 1, 0])
        }
        for (joint, side) in wings {
            let flap = resting ? 1.0 : 0.45 + 0.4 * abs(sin(t * 6))
            joint.orientation = simd_quatf(angle: side * flap, axis: [0, 0, 1])
        }
        for (joint, side, rest) in sway {
            joint.orientation = simd_quatf(angle: rest + side * 0.12 * sin(t * 1.8) * calm, axis: [0, 0, 1])
        }
        for (index, segment) in segments.enumerated() {
            segment.position.y = 0.012 * max(0, sin(t * 4 - Float(index) * 0.9)) * calm
        }
        orbit?.orientation = simd_quatf(angle: t * 0.9, axis: [0, 1, 0])
    }
}
