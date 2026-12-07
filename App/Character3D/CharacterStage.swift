import RealityKit
import SwiftUI

/// Holds the scene state the update loop reads, so pose and rotation changes don't rebuild the model.
@MainActor
final class StageRuntime {
    var rig: CharacterRig?
    var subscription: EventSubscription?
    var time: Float = 0
    var motion: CharacterMotion = .idle
    var yaw: Float = 0.45
    var animating = true
}

/// A rotatable 3D character on a small low-poly platform. Drag sideways to turn it.
struct CharacterStage: View {
    let appearance: Appearance
    let gear: [GearSlot: Gear]
    var motion: CharacterMotion = .idle
    var petID: String?
    var petStage = 1
    var initialYaw: Float = 0.45
    /// Frames the head and shoulders, for reviewing faces.
    var closeUp = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("rpg.animations") private var animations = true
    @State private var runtime = StageRuntime()
    @State private var yaw: Float?
    @State private var dragStart: Float?

    private var signature: String {
        let items = gear.values.map(\.id).sorted().joined(separator: ",")
        return [appearance.skin, appearance.hair, appearance.hairstyle, appearance.clothes, appearance.beard ?? "",
                items, petID ?? "", String(petStage)].joined(separator: "|")
    }

    private var sky: Color {
        switch gear[.background]?.color {
        case "purple": Color(red: 0.32, green: 0.27, blue: 0.42)
        case "night": Color(red: 0.13, green: 0.14, blue: 0.24)
        case "gold": Color(red: 0.72, green: 0.58, blue: 0.40)
        case "honey": Color(red: 0.66, green: 0.48, blue: 0.30)
        case "red": Color(red: 0.62, green: 0.36, blue: 0.30)
        case "green": Color(red: 0.40, green: 0.52, blue: 0.40)
        default: Color(red: 0.45, green: 0.56, blue: 0.66)
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [sky, sky.opacity(0.55), Color(red: 0.2, green: 0.24, blue: 0.16)],
                           startPoint: .top, endPoint: .bottom)
            RealityView { content in
                content.camera = .virtual
                let rig = CharacterRig.build(appearance: appearance, gear: gear, petID: petID, petStage: petStage)
                content.add(rig.root)
                content.add(Self.ground())
                for light in Self.lights() { content.add(light) }
                let camera = PerspectiveCamera()
                camera.camera.fieldOfViewInDegrees = 32
                if closeUp {
                    camera.look(at: [0, 1.56, 0], from: [0, 1.62, 1.25], relativeTo: nil)
                } else {
                    camera.look(at: [0, 0.92, 0], from: [0, 1.2, 4.1], relativeTo: nil)
                }
                content.add(camera)
                let runtime = runtime
                runtime.rig = rig
                runtime.motion = motion
                runtime.yaw = yaw ?? initialYaw
                rig.animate(time: 0, motion: motion, yaw: runtime.yaw)
                runtime.subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                    MainActor.assumeIsolated {
                        if runtime.animating { runtime.time += Float(event.deltaTime) }
                        runtime.rig?.animate(time: runtime.time, motion: runtime.motion, yaw: runtime.yaw)
                    }
                }
            } update: { _ in
                runtime.motion = motion
                runtime.yaw = yaw ?? initialYaw
                runtime.animating = animations && !systemReduceMotion
            }
            .id(signature)
        }
        // Simultaneous, and only for mostly sideways drags, so vertical swipes still scroll the page.
        .simultaneousGesture(DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let start = dragStart ?? (yaw ?? initialYaw)
                dragStart = start
                yaw = start + Float(value.translation.width) * 0.012
            }
            .onEnded { _ in dragStart = nil })
        .accessibilityElement()
        .accessibilityLabel("Character preview")
        .accessibilityHint("Drag left or right to turn the character")
        .accessibilityAdjustableAction { direction in
            let step: Float = direction == .increment ? 0.5 : -0.5
            yaw = (yaw ?? initialYaw) + step
        }
    }

    static func ground() -> Entity {
        let ground = Entity()
        ground.addChild(LowPoly.part("grass", LowPoly.prism(sides: 9, -0.06, 0, bottomRadius: 1.05, topRadius: 1.0, rotation: 0.2),
                                     color: Palette.color("grass")))
        ground.addChild(LowPoly.part("soil", LowPoly.prism(sides: 9, -0.22, -0.06, bottomRadius: 0.8, topRadius: 1.05, rotation: 0.2),
                                     color: Palette.color("earth")))
        return ground
    }

    /// Key, fill and rim lights aimed at a subject about `scale` meters tall. Directional lights don't fade with
    /// distance, so the same intensities suit a small pet and a tall boss.
    static func lights(scale: Float = 1.8) -> [Entity] {
        let target: SIMD3<Float> = [0, scale / 2, 0]
        let size = scale / 1.8
        let key = DirectionalLight()
        key.light.intensity = 2_600
        key.look(at: target, from: target + [1.6, 2.3, 2.6] * size, relativeTo: nil)
        let fill = DirectionalLight()
        fill.light.intensity = 900
        fill.look(at: target, from: target + [-2.4, 0.5, 1.2] * size, relativeTo: nil)
        let rim = DirectionalLight()
        rim.light.intensity = 700
        rim.look(at: target, from: target + [0, 1.3, -3] * size, relativeTo: nil)
        return [key, fill, rim]
    }
}

/// Preset characters for screenshots in automated runs, opened with the --character-gallery launch argument.
struct CharacterGallery: View {
    private static func items(_ ids: [String]) -> [GearSlot: Gear] {
        Dictionary(uniqueKeysWithValues: ids.compactMap { id in Gear.catalog.first { $0.id == id } }.map { ($0.slot, $0) })
    }

    private let presets: [(String, Appearance, [GearSlot: Gear], CharacterMotion, String?)] = [
        ("Beginner", Appearance(), [:], .idle, "sprout"),
        ("Steel warrior", Appearance(skin: "paper", hair: "night", hairstyle: "Short", clothes: "blue", beard: "Full beard"),
         CharacterGallery.items(["steel-helm", "steel-platebody", "steel-platelegs", "steel-sword", "steel-kiteshield", "trailboots"]), .idle, nil),
        ("Hardleather ranger", Appearance(skin: "umber", hair: "brown", hairstyle: "Ponytail", clothes: "green"),
         CharacterGallery.items(["hardleather-coif", "hardleather-jerkin", "hardleather-chaps", "hardleather-vambraces", "hardleather-bow", "violetcape"]),
         .walk, "fox"),
        ("Arcanist mage", Appearance(skin: "honey", hair: "white", hairstyle: "Long", clothes: "purple", beard: "Goatee"),
         CharacterGallery.items(["arcanist-hat", "arcanist-robetop", "arcanist-robeskirt", "arcanist-staff"]), .study, "moth"),
        ("Starmetal champion", Appearance(skin: "olive", hair: "auburn", hairstyle: "Tuft", clothes: "red"),
         CharacterGallery.items(["starmetal-helm", "starmetal-platebody", "starmetal-platelegs", "starmetal-sword", "starmetal-kiteshield", "maxcape"]),
         .attack, nil),
        ("Seasonal", Appearance(skin: "ebony", hair: "gold", hairstyle: "Short", clothes: "gold", beard: "Moustache"),
         CharacterGallery.items(["sun-hat", "tide-cape", "embergloves", "moonward", "ironblade", "dusklegs"]), .levelUp, nil)
    ]

    var body: some View {
        VStack(spacing: 8) {
            Text("Character gallery").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(presets.indices, id: \.self) { index in
                    let preset = presets[index]
                    VStack(spacing: 2) {
                        CharacterStage(appearance: preset.1, gear: preset.2, motion: preset.3, petID: preset.4, petStage: 3,
                                       initialYaw: index.isMultiple(of: 2) ? 0.45 : -0.6)
                            .frame(height: 230)
                            .clipShape(.rect(cornerRadius: 10))
                        Text(preset.0).font(.caption)
                    }
                }
            }
        }
        .padding(8)
    }
}

/// Pets at every stage, bosses before and after defeat, and faces with each expression, for screenshots in automated
/// runs. Opened with the --creature-gallery, --boss-gallery or --face-gallery launch argument.
struct CreatureGallery: View {
    enum Mode { case pets, bosses, faces }
    let mode: Mode

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.headline)
            switch mode {
            case .pets:
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(["sprout", "fox", "moth"], id: \.self) { species in
                        GridRow {
                            ForEach(1...4, id: \.self) { stage in
                                VStack(spacing: 1) {
                                    PetPortrait(species: species, color: "green", stage: stage)
                                    Text(PetSpecies.find(species)?.stages[stage - 1] ?? species).font(.caption2).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            case .bosses:
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(BossLook.allCases) { look in
                        GridRow {
                            BossPortrait(look: look, won: false, interactive: false)
                            BossPortrait(look: look, won: true, interactive: false)
                        }
                    }
                }
            case .faces:
                let people: [(Appearance, CharacterMotion)] = [
                    (Appearance(), .idle),
                    (Appearance(skin: "umber", hair: "brown", hairstyle: "Ponytail", clothes: "green"), .levelUp),
                    (Appearance(skin: "paper", hair: "night", hairstyle: "Short", clothes: "blue", beard: "Full beard"), .attack),
                    (Appearance(skin: "honey", hair: "white", hairstyle: "Bald", clothes: "purple", beard: "Goatee"), .rest)
                ]
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(people.indices, id: \.self) { index in
                        VStack(spacing: 2) {
                            CharacterStage(appearance: people[index].0, gear: [:], motion: people[index].1,
                                           initialYaw: index.isMultiple(of: 2) ? 0.25 : -0.35, closeUp: true)
                                .frame(height: 220)
                                .clipShape(.rect(cornerRadius: 10))
                            Text(people[index].1.title).font(.caption)
                        }
                    }
                }
            }
        }
        .padding(8)
    }

    private var title: String {
        switch mode {
        case .pets: "Pet gallery"
        case .bosses: "Boss gallery"
        case .faces: "Face gallery"
        }
    }
}
