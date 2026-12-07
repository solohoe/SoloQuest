import RealityKit
import UIKit

/// Builds angular, flat-shaded solids in the style of classic low-poly MMORPG models.
/// Every triangle gets its own vertices and face normal, so surfaces stay faceted under lighting.
enum LowPoly {
    typealias Point = SIMD3<Float>
    typealias Triangle = (Point, Point, Point)

    /// A tapered box from y0 to y1. Sizes are width (x) and depth (z). Top can shift to lean or point the shape.
    static func box(_ y0: Float, _ y1: Float, bottom: SIMD2<Float>, top: SIMD2<Float>,
                    at center: Point = .zero, topShift: SIMD2<Float> = .zero) -> [Triangle] {
        func ring(_ y: Float, _ size: SIMD2<Float>, _ shift: SIMD2<Float>) -> [Point] {
            let x = size.x / 2, z = size.y / 2
            return [Point(-x + shift.x, y, -z + shift.y), Point(x + shift.x, y, -z + shift.y),
                    Point(x + shift.x, y, z + shift.y), Point(-x + shift.x, y, z + shift.y)].map { $0 + center }
        }
        let corners = ring(y0, bottom, .zero) + ring(y1, top, topShift)
        let quads = [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
        return solid(corners, quads: quads)
    }

    /// A box with the same size at both ends.
    static func block(_ y0: Float, _ y1: Float, size: SIMD2<Float>, at center: Point = .zero) -> [Triangle] {
        box(y0, y1, bottom: size, top: size, at: center)
    }

    /// An n-sided prism or frustum along y, useful for rounded shields, ground and wizard hats.
    static func prism(sides: Int, _ y0: Float, _ y1: Float, bottomRadius: Float, topRadius: Float,
                      at center: Point = .zero, rotation: Float = 0) -> [Triangle] {
        oval(sides: sides, y0, y1, bottom: [bottomRadius, bottomRadius], top: [topRadius, topRadius],
             at: center, rotation: rotation)
    }

    /// A faceted, tapered oval along y with separate x and z radii. Limbs, torsos and heads use eight sides
    /// with a flat face toward the front, which gives the angular but not boxy look of classic low-poly models.
    static func oval(sides: Int = 8, _ y0: Float, _ y1: Float, bottom: SIMD2<Float>, top: SIMD2<Float>,
                     at center: Point = .zero, rotation: Float = .pi / 8, topShift: SIMD2<Float> = .zero) -> [Triangle] {
        let ring: (Float, SIMD2<Float>, SIMD2<Float>) -> [Point] = { y, radius, shift in
            (0..<sides).map { index in
                let angle = rotation + Float(index) / Float(sides) * 2 * .pi
                return Point(cos(angle) * radius.x + shift.x, y, sin(angle) * radius.y + shift.y) + center
            }
        }
        let corners = ring(y0, bottom, .zero) + ring(y1, top, topShift)
        var quads: [[Int]] = [Array(0..<sides), Array(sides..<(2 * sides))]
        for index in 0..<sides {
            let next = (index + 1) % sides
            quads.append([index, next, sides + next, sides + index])
        }
        return solid(corners, quads: quads)
    }

    /// Turns convex faces into outward-facing triangles. Degenerate faces, such as a pointed tip, are skipped.
    private static func solid(_ corners: [Point], quads: [[Int]]) -> [Triangle] {
        let center = corners.reduce(Point.zero, +) / Float(corners.count)
        var triangles: [Triangle] = []
        for face in quads {
            for index in 1..<(face.count - 1) {
                let a = corners[face[0]]
                var b = corners[face[index]], c = corners[face[index + 1]]
                let normal = simd_cross(b - a, c - a)
                guard simd_length(normal) > 1e-7 else { continue }
                if simd_dot(normal, (a + b + c) / 3 - center) < 0 { swap(&b, &c) }
                triangles.append((a, b, c))
            }
        }
        return triangles
    }

    /// Rotates and then moves a set of triangles, for parts built along y that should lie another way.
    static func transform(_ triangles: [Triangle], rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]),
                          offset: Point = .zero) -> [Triangle] {
        triangles.map { (rotation.act($0.0) + offset, rotation.act($0.1) + offset, rotation.act($0.2) + offset) }
    }

    /// An oval lying along z from z0 to z1, such as an animal's body or a tail segment.
    /// Sizes are the full (width, height) at the back (z0) and front (z1) ends.
    static func lying(_ z0: Float, _ z1: Float, back: SIMD2<Float>, front: SIMD2<Float>, at center: Point = .zero,
                      sides: Int = 8) -> [Triangle] {
        // Built along y, then turned a quarter about x so +y points toward +z.
        let shape = oval(sides: sides, z0, z1, bottom: back / 2, top: front / 2)
        return transform(shape, rotation: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]), offset: center)
    }

    /// A flat convex outline in the x-z plane with a little thickness along y, such as a wing, leaf or petal.
    static func plate(_ outline: [SIMD2<Float>], thickness: Float = 0.008, at center: Point = .zero) -> [Triangle] {
        let half = thickness / 2
        let count = outline.count
        let corners = outline.map { Point($0.x, -half, $0.y) + center } + outline.map { Point($0.x, half, $0.y) + center }
        var quads: [[Int]] = [Array(0..<count), Array(count..<(2 * count))]
        for index in 0..<count {
            let next = (index + 1) % count
            quads.append([index, next, count + next, count + index])
        }
        return solid(corners, quads: quads)
    }

    /// A diamond leaf or petal of the given length along +x from the origin.
    static func leaf(length: Float, width: Float, thickness: Float = 0.008) -> [Triangle] {
        plate([[0, 0], [length * 0.45, width / 2], [length, 0], [length * 0.45, -width / 2]], thickness: thickness)
    }

    /// A faceted gem shape: two pyramids joined at the middle.
    static func gem(sides: Int = 4, radius: Float, height: Float, at center: Point = .zero) -> [Triangle] {
        prism(sides: sides, center.y, center.y + height / 2, bottomRadius: radius, topRadius: 0, at: [center.x, 0, center.z]) +
            prism(sides: sides, center.y, center.y - height / 2, bottomRadius: radius, topRadius: 0, at: [center.x, 0, center.z])
    }

    static func mesh(_ triangles: [Triangle]) -> MeshResource? {
        guard !triangles.isEmpty else { return nil }
        var positions: [Point] = []
        var normals: [Point] = []
        positions.reserveCapacity(triangles.count * 3)
        normals.reserveCapacity(triangles.count * 3)
        for (a, b, c) in triangles {
            let normal = simd_normalize(simd_cross(b - a, c - a))
            positions.append(contentsOf: [a, b, c])
            normals.append(contentsOf: [normal, normal, normal])
        }
        var descriptor = MeshDescriptor(name: "lowpoly")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles((0..<UInt32(positions.count)).map { $0 })
        return try? MeshResource.generate(from: [descriptor])
    }

    /// A matte or metal surface. A little emission stands in for ambient light, keeping shadowed faces readable.
    static func material(_ color: UIColor, metal: Bool = false) -> RealityKit.Material {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: metal ? 0.5 : 0.95)
        material.metallic = .init(floatLiteral: metal ? 0.35 : 0)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = 0.28
        material.faceCulling = .none
        return material
    }

    /// A surface that gives off its own light, for embers, lanterns, runes and glowing eyes.
    static func glow(_ color: UIColor, strength: Float = 1.6) -> RealityKit.Material {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: 0.6)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = strength
        material.faceCulling = .none
        return material
    }

    static func part(_ name: String, _ triangles: [Triangle], color: UIColor, metal: Bool = false,
                     glowing: Bool = false) -> ModelEntity {
        let entity = ModelEntity()
        entity.name = name
        if let mesh = mesh(triangles) {
            entity.model = ModelComponent(mesh: mesh, materials: [glowing ? glow(color) : material(color, metal: metal)])
        }
        return entity
    }

    /// An empty joint at a position, so the parts added to it turn around that point.
    static func joint(_ name: String, at position: Point = .zero) -> Entity {
        let entity = Entity()
        entity.name = name
        entity.position = position
        return entity
    }
}

/// Muted fantasy colors for skin, hair, cloth and metals.
enum Palette {
    static func color(_ name: String) -> UIColor {
        let rgb: (CGFloat, CGFloat, CGFloat)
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
        case "grey": rgb = (0.52, 0.52, 0.50)
        case "white": rgb = (0.84, 0.83, 0.78)
        case "green": rgb = (0.30, 0.44, 0.24)
        case "blue": rgb = (0.25, 0.35, 0.55)
        case "purple": rgb = (0.40, 0.28, 0.50)
        case "trousers": rgb = (0.34, 0.27, 0.20)
        case "shoes": rgb = (0.24, 0.17, 0.12)
        case "belt": rgb = (0.20, 0.14, 0.10)
        case "copper": rgb = (0.66, 0.40, 0.24)
        case "iron": rgb = (0.38, 0.38, 0.40)
        case "steel": rgb = (0.60, 0.62, 0.64)
        case "moonsilver": rgb = (0.68, 0.76, 0.84)
        case "ember": rgb = (0.52, 0.16, 0.11)
        case "starmetal": rgb = (0.16, 0.40, 0.44)
        case "leather": rgb = (0.46, 0.31, 0.18)
        case "hardleather": rgb = (0.33, 0.21, 0.12)
        case "wyrmhide": rgb = (0.20, 0.38, 0.24)
        case "apprentice": rgb = (0.22, 0.30, 0.55)
        case "adept": rgb = (0.42, 0.22, 0.48)
        case "arcanist": rgb = (0.12, 0.11, 0.18)
        case "wood": rgb = (0.45, 0.30, 0.16)
        case "grass": rgb = (0.33, 0.45, 0.24)
        case "earth": rgb = (0.36, 0.29, 0.20)
        case "trim": rgb = (0.80, 0.66, 0.30)
        case "plume": rgb = (0.62, 0.16, 0.14)
        default: rgb = (0.50, 0.50, 0.48)
        }
        return UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
    }

    static func isMetal(_ name: String) -> Bool {
        ["copper", "iron", "steel", "moonsilver", "ember", "starmetal", "gold"].contains(name)
    }

    /// A lighter shade used for edges, trims and plate ridges.
    static func highlight(_ name: String) -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color(name).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return UIColor(hue: hue, saturation: saturation * 0.8, brightness: min(1, brightness * 1.3), alpha: 1)
    }

    static func shade(_ name: String) -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color(name).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.7, alpha: 1)
    }
}
