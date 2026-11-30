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
                camera.look(at: [0, 0.92, 0], from: [0, 1.2, 4.1], relativeTo: nil)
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

    private static func ground() -> Entity {
        let ground = Entity()
        ground.addChild(LowPoly.part("grass", LowPoly.prism(sides: 9, -0.06, 0, bottomRadius: 1.05, topRadius: 1.0, rotation: 0.2),
                                     color: Palette.color("grass")))
        ground.addChild(LowPoly.part("soil", LowPoly.prism(sides: 9, -0.22, -0.06, bottomRadius: 0.8, topRadius: 1.05, rotation: 0.2),
                                     color: Palette.color("earth")))
        return ground
    }

    private static func lights() -> [Entity] {
        let key = DirectionalLight()
        key.light.intensity = 2_600
        key.look(at: [0, 0.9, 0], from: [1.6, 3.2, 2.6], relativeTo: nil)
        let fill = DirectionalLight()
        fill.light.intensity = 900
        fill.look(at: [0, 0.9, 0], from: [-2.4, 1.4, 1.2], relativeTo: nil)
        let rim = DirectionalLight()
        rim.light.intensity = 700
        rim.look(at: [0, 0.9, 0], from: [0, 2.2, -3], relativeTo: nil)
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
