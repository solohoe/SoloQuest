import RealityKit
import SwiftUI

/// A pet or boss shown on its own.
enum Creature: Hashable {
    case pet(String, stage: Int)
    case boss(BossLook, defeated: Bool)
}

/// Holds what the update loop reads, so turning the model doesn't rebuild it.
@MainActor
final class CreatureRuntime {
    var animate: (@MainActor (Float) -> Void)?
    var root: Entity?
    var subscription: EventSubscription?
    var time: Float = 0
    var yaw: Float = 0.35
    var animating = true
}

/// A 3D pet or boss on a small platform, framed to fit whatever size it is drawn at.
struct CreatureStage: View {
    let creature: Creature
    /// Turns the model with sideways drags. Off in list rows, where a drag would fight the row's link.
    var interactive = false
    /// Small thumbnails can stay still to keep lists light.
    var animated = true
    var aspect: Float = 4 / 3
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("rpg.animations") private var animations = true
    @State private var runtime = CreatureRuntime()
    @State private var yaw: Float?
    @State private var dragStart: Float?

    private var initialYaw: Float {
        if case .boss = creature { return 0.3 }
        return 0.6
    }

    private var background: [Color] {
        switch creature {
        case .pet:
            [Color(red: 0.52, green: 0.64, blue: 0.74), Color(red: 0.66, green: 0.74, blue: 0.70)]
        case .boss(_, let defeated):
            defeated
                ? [Color(red: 0.56, green: 0.44, blue: 0.26), Color(red: 0.24, green: 0.18, blue: 0.14)]
                : [Color(red: 0.20, green: 0.16, blue: 0.30), Color(red: 0.08, green: 0.07, blue: 0.12)]
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: background, startPoint: .top, endPoint: .bottom)
            RealityView { content in
                content.camera = .virtual
                let runtime = runtime
                let model: Entity
                switch creature {
                case let .pet(id, stage):
                    let rig = PetRig.build(id, stage: stage)
                    model = rig.root
                    runtime.animate = { rig.animate(time: $0, resting: false) }
                case let .boss(look, defeated):
                    let rig = BossRig.build(look, defeated: defeated)
                    model = rig.root
                    runtime.animate = { rig.animate(time: $0) }
                }
                runtime.root = model
                runtime.yaw = yaw ?? initialYaw
                content.add(model)
                content.add(Self.frame(model, aspect: aspect))
                for light in CharacterStage.lights(scale: Self.size(of: model)) { content.add(light) }
                let ground = CharacterStage.ground()
                let bounds = model.visualBounds(relativeTo: nil)
                let reach = max(bounds.extents.x, bounds.extents.z) * 0.62 + 0.04
                ground.scale = [reach, reach * 0.5 + 0.1, reach]
                content.add(ground)
                runtime.subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                    MainActor.assumeIsolated {
                        if runtime.animating { runtime.time += Float(event.deltaTime) }
                        runtime.root?.orientation = simd_quatf(angle: runtime.yaw, axis: [0, 1, 0])
                        runtime.animate?(runtime.time)
                    }
                }
            } update: { _ in
                runtime.yaw = yaw ?? initialYaw
                runtime.animating = animated && animations && !systemReduceMotion
            }
            .id(creature)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard interactive, abs(value.translation.width) > abs(value.translation.height) else { return }
                let start = dragStart ?? (yaw ?? initialYaw)
                dragStart = start
                yaw = start + Float(value.translation.width) * 0.012
            }
            .onEnded { _ in dragStart = nil })
    }

    private static func size(of model: Entity) -> Float {
        let extents = model.visualBounds(relativeTo: nil).extents
        return max(extents.x, extents.y, extents.z)
    }

    /// A camera that fits the model's height and width, with room for wings, orbits and swinging tails.
    private static func frame(_ model: Entity, aspect: Float) -> PerspectiveCamera {
        let bounds = model.visualBounds(relativeTo: nil)
        let center = bounds.center
        let extents = bounds.extents
        let fov: Float = 30
        let fit = max(extents.y, max(extents.x, extents.z) / max(0.5, aspect)) * 1.3
        let distance = fit / 2 / tan(fov / 2 * .pi / 180) + max(extents.x, extents.z) / 2
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = fov
        let target: SIMD3<Float> = [center.x, center.y, center.z]
        camera.look(at: target, from: target + [0, max(extents.y, max(extents.x, extents.z) * 0.6) * 0.3, distance], relativeTo: nil)
        return camera
    }
}
