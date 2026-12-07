import RealityKit
import UIKit

/// Original low-poly bosses: an armored guardian, a floating wisp and a mossy stone golem.
/// A defeated boss slumps with its lights out, beside a pile of gold.
@MainActor
final class BossRig {
    typealias T = LowPoly.Triangle
    typealias P = LowPoly.Point

    let root = Entity()
    let look: BossLook
    let defeated: Bool
    private let body = LowPoly.joint("bossBodyJoint")
    private var head: Entity?
    private var arms: [(joint: Entity, side: Float)] = []
    private var eyes: [Entity] = []
    private var spinners: [(joint: Entity, speed: Float)] = []
    private var floatHeight: Float = 0

    private init(look: BossLook, defeated: Bool) {
        self.look = look
        self.defeated = defeated
    }

    static func build(_ look: BossLook, defeated: Bool) -> BossRig {
        let rig = BossRig(look: look, defeated: defeated)
        rig.root.name = "boss"
        rig.root.addChild(rig.body)
        switch look {
        case .guardian: rig.buildGuardian()
        case .wisp: rig.buildWisp()
        case .golem: rig.buildGolem()
        }
        if defeated { rig.addTreasure() }
        rig.animate(time: 0)
        return rig
    }

    private func add(_ name: String, _ triangles: [T], _ color: UIColor, to parent: Entity? = nil,
                     metal: Bool = false, glowing: Bool = false) {
        (parent ?? body).addChild(LowPoly.part(name, triangles, color: color, metal: metal, glowing: glowing))
    }

    /// Glowing eyes while the boss fights, dark once it's beaten.
    private func addEyes(to parent: Entity, at center: P, spacing: Float, size: SIMD2<Float>, color: UIColor) {
        for side: Float in [-1, 1] {
            let joint = LowPoly.joint("bossEyeJoint", at: center + [spacing * side, 0, 0])
            add("bossEye", LowPoly.block(-size.y / 2, size.y / 2, size: [size.x, 0.02]),
                defeated ? Palette.color("night") : color, to: joint, glowing: !defeated)
            parent.addChild(joint)
            eyes.append(joint)
        }
    }

    // MARK: Guardian

    private func buildGuardian() {
        let armor = CreatureColor.rgb(0.40, 0.30, 0.56)
        let trim = Palette.color("trim")
        let under = Palette.color("night")
        let glow = CreatureColor.eyeGlow
        for side: Float in [-1, 1] {
            add("bossLeg", LowPoly.oval(0.08, 0.86, bottom: [0.1, 0.11], top: [0.13, 0.14], at: [0.17 * side, 0, 0]), under)
            add("greave", LowPoly.oval(0.1, 0.5, bottom: [0.12, 0.13], top: [0.135, 0.145], at: [0.17 * side, 0, 0.01]),
                armor, metal: true)
            add("bossFoot", LowPoly.box(0, 0.1, bottom: [0.22, 0.34], top: [0.18, 0.22], at: [0.17 * side, 0, 0.05]), armor,
                metal: true)
        }
        add("tasset", LowPoly.oval(0.72, 0.98, bottom: [0.36, 0.26], top: [0.28, 0.2]), armor, metal: true)
        add("bossTorso", LowPoly.oval(0.95, 1.7, bottom: [0.3, 0.22], top: [0.46, 0.28]), armor, metal: true)
        add("chestRune", LowPoly.gem(radius: 0.07, height: 0.2, at: [0, 1.32, 0.27]), defeated ? under : glow,
            glowing: !defeated)
        add("gorget", LowPoly.oval(1.66, 1.76, bottom: [0.24, 0.2], top: [0.2, 0.17]), trim, metal: true)

        let helm = LowPoly.joint("bossHeadJoint", at: [0, 1.74, 0])
        add("bossHelm", LowPoly.oval(0, 0.34, bottom: [0.16, 0.17], top: [0.17, 0.18], topShift: [0, -0.01]), armor,
            to: helm, metal: true)
        add("helmCrest", LowPoly.box(0.28, 0.42, bottom: [0.04, 0.3], top: [0.02, 0.22]), trim, to: helm, metal: true)
        add("visorSlit", LowPoly.block(0.15, 0.19, size: [0.24, 0.02], at: [0, 0, 0.16]), under, to: helm)
        addEyes(to: helm, at: [0, 0.17, 0.175], spacing: 0.06, size: [0.06, 0.025], color: glow)
        for side: Float in [-1, 1] {
            add("horn", LowPoly.box(0.2, 0.3, bottom: [0.06, 0.07], top: [0.02, 0.03], at: [0.17 * side, 0, 0],
                                    topShift: [0.14 * side, 0.02]), Palette.color("white"), to: helm)
            add("hornTip", LowPoly.box(0.3, 0.44, bottom: [0.02, 0.03], top: [0, 0], at: [0.31 * side, 0, 0.02],
                                       topShift: [0.02 * side, 0.02]), Palette.color("white"), to: helm)
        }
        body.addChild(helm)
        head = helm

        for side: Float in [-1, 1] {
            add("pauldron", LowPoly.oval(1.48, 1.72, bottom: [0.2, 0.2], top: [0.13, 0.15], at: [0.46 * side, 0, 0]), armor,
                metal: true)
            add("pauldronSpike", LowPoly.box(1.66, 1.86, bottom: [0.06, 0.06], top: [0, 0], at: [0.5 * side, 0, 0]), trim,
                metal: true)
            let arm = LowPoly.joint("bossArmJoint", at: [0.5 * side, 1.56, 0])
            add("bossArm", LowPoly.oval(-0.62, 0, bottom: [0.1, 0.1], top: [0.12, 0.12]), under, to: arm)
            add("gauntlet", LowPoly.oval(-0.78, -0.38, bottom: [0.1, 0.11], top: [0.13, 0.14]), armor, to: arm, metal: true)
            body.addChild(arm)
            arms.append((arm, side))
        }

        // A greatsword planted in the ground before it.
        let sword = LowPoly.joint("bossSword", at: [0.34, 0, 0.42])
        add("bossBlade", LowPoly.box(0.0, 1.0, bottom: [0.02, 0.02], top: [0.13, 0.03]), Palette.color("steel"), to: sword,
            metal: true)
        add("bossGuard", LowPoly.block(1.0, 1.06, size: [0.36, 0.07]), trim, to: sword, metal: true)
        add("bossGrip", LowPoly.block(1.06, 1.3, size: [0.045, 0.045]), Palette.color("belt"), to: sword)
        add("bossPommel", LowPoly.gem(radius: 0.05, height: 0.1, at: [0, 1.34, 0]), defeated ? under : glow, to: sword,
            glowing: !defeated)
        root.addChild(sword)
    }

    // MARK: Wisp

    private func buildWisp() {
        floatHeight = defeated ? 0.25 : 0.9
        let flame = defeated ? CreatureColor.rgb(0.36, 0.42, 0.52) : CreatureColor.rgb(0.36, 0.72, 0.98)
        let inner = defeated ? CreatureColor.rgb(0.5, 0.56, 0.64) : CreatureColor.rgb(0.78, 0.96, 1.0)
        let lit = !defeated
        // A glowing crystal heart with a face, crowned by flames and trailing a wisp below.
        add("wispCore", LowPoly.gem(sides: 6, radius: 0.27, height: 0.56, at: [0, 0.28, 0]), inner, glowing: lit)
        let flames = LowPoly.joint("wispFlames", at: [0, 0.42, 0])
        for (index, scale) in [Float(1), 0.74, 0.5].enumerated() {
            let layer = LowPoly.joint("wispLayer")
            layer.orientation = simd_quatf(angle: Float(index) * 0.5, axis: [0, 1, 0])
            add("wispFlame", LowPoly.prism(sides: 6, 0.02 * Float(index), 0.95 * scale, bottomRadius: 0.24 * scale + 0.04,
                                           topRadius: 0), flame, to: layer, glowing: lit)
            flames.addChild(layer)
        }
        body.addChild(flames)
        spinners.append((flames, 0.6))
        add("wispTail", LowPoly.prism(sides: 6, 0.06, -0.5, bottomRadius: 0.17, topRadius: 0), flame, glowing: lit)

        let face = LowPoly.joint("bossHeadJoint", at: [0, 0.27, 0])
        addEyes(to: face, at: [0, 0.03, 0.235], spacing: 0.085, size: [0.075, 0.045], color: Palette.color("night"))
        body.addChild(face)
        head = face

        let shards = LowPoly.joint("wispShards", at: [0, 0.35, 0])
        for index in 0..<5 {
            let angle = Float(index) / 5 * 2 * .pi
            let radius: Float = defeated ? 0.75 : 0.62
            let y: Float = defeated ? -0.55 : 0.12 * sin(Float(index) * 1.7)
            add("wispShard", LowPoly.gem(radius: 0.06, height: 0.2, at: [cos(angle) * radius, y, sin(angle) * radius]),
                inner, to: shards, glowing: lit)
        }
        body.addChild(shards)
        if !defeated { spinners.append((shards, -1.1)) }
    }

    // MARK: Golem

    private func buildGolem() {
        let stone = CreatureColor.rgb(0.50, 0.48, 0.44)
        let dark = CreatureColor.rgb(0.36, 0.34, 0.32)
        let moss = CreatureColor.moss
        let glow = defeated ? Palette.color("night") : CreatureColor.rgb(1.0, 0.62, 0.20)
        for side: Float in [-1, 1] {
            add("bossLeg", LowPoly.oval(sides: 6, 0, 0.62, bottom: [0.2, 0.2], top: [0.17, 0.17], at: [0.24 * side, 0, 0],
                                        rotation: 0.3), dark)
        }
        add("bossTorso", LowPoly.oval(sides: 7, 0.55, 1.5, bottom: [0.4, 0.32], top: [0.56, 0.38], rotation: 0.2), stone)
        add("chestRune", LowPoly.box(0.9, 1.22, bottom: [0.04, 0.02], top: [0.16, 0.02], at: [0, 0, 0.36]), glow,
            glowing: !defeated)
        add("chestRune", LowPoly.block(1.04, 1.08, size: [0.22, 0.02], at: [0, 0, 0.365]), glow, glowing: !defeated)
        for (x, z) in [(-0.3, 0.12), (0.34, -0.06)] {
            add("moss", LowPoly.oval(sides: 6, 1.42, 1.56, bottom: [0.22, 0.2], top: [0.16, 0.14], at: [Float(x), 0, Float(z)]),
                moss)
        }

        let head = LowPoly.joint("bossHeadJoint", at: [0, 1.46, 0.06])
        add("bossHead", LowPoly.oval(sides: 6, 0, 0.38, bottom: [0.22, 0.2], top: [0.18, 0.17], rotation: 0.5), stone, to: head)
        add("brow", LowPoly.box(0.22, 0.29, bottom: [0.4, 0.1], top: [0.36, 0.08], at: [0, 0, 0.14]), dark, to: head)
        addEyes(to: head, at: [0, 0.18, 0.2], spacing: 0.08, size: [0.07, 0.05], color: glow)
        add("mossCap", LowPoly.oval(sides: 6, 0.33, 0.43, bottom: [0.18, 0.16], top: [0.1, 0.1]), moss, to: head)
        body.addChild(head)
        self.head = head

        for side: Float in [-1, 1] {
            let arm = LowPoly.joint("bossArmJoint", at: [0.62 * side, 1.34, 0])
            add("shoulderRock", LowPoly.oval(sides: 6, -0.16, 0.2, bottom: [0.2, 0.2], top: [0.17, 0.17], rotation: 0.4),
                stone, to: arm)
            add("bossArm", LowPoly.oval(sides: 6, -0.75, -0.1, bottom: [0.15, 0.15], top: [0.13, 0.13]), dark, to: arm)
            add("fist", LowPoly.oval(sides: 6, -1.05, -0.72, bottom: [0.18, 0.18], top: [0.22, 0.22], rotation: 0.2), stone,
                to: arm)
            body.addChild(arm)
            arms.append((arm, side))
        }
    }

    /// Coins and floating sparkles beside a beaten boss.
    private func addTreasure() {
        let gold = Palette.color("trim")
        let pile = LowPoly.joint("treasure", at: [-0.55, 0, 0.45])
        for (index, spot) in [P(0, 0, 0), P(0.1, 0, 0.04), P(-0.06, 0, 0.08), P(0.03, 0.035, 0.03), P(0.12, 0, -0.06)].enumerated() {
            add("coin", LowPoly.prism(sides: 8, spot.y, spot.y + 0.03, bottomRadius: 0.07, topRadius: 0.07,
                                      at: [spot.x, 0, spot.z], rotation: Float(index) * 0.4), gold, to: pile, metal: true)
        }
        add("chest", LowPoly.box(0, 0.2, bottom: [0.32, 0.22], top: [0.3, 0.2], at: [0.18, 0, -0.18]), Palette.color("wood"),
            to: pile)
        add("chestLid", LowPoly.box(0.2, 0.27, bottom: [0.32, 0.22], top: [0.26, 0.14], at: [0.18, 0, -0.18]), gold, to: pile,
            metal: true)
        root.addChild(pile)
        let sparkles = LowPoly.joint("victorySparkles", at: [0, 1.6, 0])
        for index in 0..<4 {
            let angle = Float(index) / 4 * 2 * .pi
            add("sparkle", LowPoly.gem(radius: 0.04, height: 0.12, at: [cos(angle) * 0.7, 0.1 * Float(index % 2), sin(angle) * 0.7]),
                CreatureColor.star, to: sparkles, glowing: true)
        }
        root.addChild(sparkles)
        spinners.append((sparkles, 0.5))
    }

    // MARK: Animation

    func animate(time t: Float) {
        let breathe = sin(t * 1.4)
        switch look {
        case .wisp:
            body.position.y = floatHeight + (defeated ? 0 : 0.08 * sin(t * 1.6))
            body.orientation = defeated ? simd_quatf(angle: 0.5, axis: [0, 0, 1]) : simd_quatf(angle: 0, axis: [0, 1, 0])
            body.scale = .init(repeating: defeated ? 0.8 : 1 + 0.03 * breathe)
        case .guardian, .golem:
            // Beaten guardians and golems sink forward to one side.
            body.position.y = defeated ? -0.32 : 0.01 * breathe
            body.orientation = defeated
                ? simd_quatf(angle: 0.32, axis: [1, 0, 0]) * simd_quatf(angle: 0.12, axis: [0, 0, 1])
                : simd_quatf(angle: 0.015 * breathe, axis: [1, 0, 0])
            for (joint, side) in arms {
                let swing = defeated ? 0.05 : 0.08 * sin(t * 1.1 + side)
                joint.orientation = simd_quatf(angle: (defeated ? 0.5 : 0.1) * side, axis: [0, 0, 1]) *
                    simd_quatf(angle: swing, axis: [1, 0, 0])
            }
        }
        head?.orientation = defeated
            ? simd_quatf(angle: 0.45, axis: [1, 0, 0])
            : simd_quatf(angle: 0.2 * sin(t * 0.45), axis: [0, 1, 0])
        let pulse: Float = defeated ? 1 : 1 + 0.15 * max(0, sin(t * 2.4))
        for eye in eyes { eye.scale = [pulse, pulse, 1] }
        for (joint, speed) in spinners {
            joint.orientation = simd_quatf(angle: t * speed, axis: [0, 1, 0])
        }
    }
}
