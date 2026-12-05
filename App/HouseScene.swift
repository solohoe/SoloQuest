import SwiftUI

/// Where the character is in the home and what they're doing.
struct HouseSpot: Equatable {
    var emote: WidgetEmote
    /// The tile column of the character's center, in tiles from the left wall.
    var column: Double
    /// The floor row the character stands on, from the back wall.
    var row: Double
    /// The bed the character is asleep in, if any.
    var bed: UUID?
    var activity: String
}

/// Chooses what the character does at home: sleeping at night, otherwise wandering to furniture that suits each activity.
enum HouseLife {
    static let period: TimeInterval = 20
    static let walk: TimeInterval = 1.6

    private struct Activity {
        let emote: WidgetEmote
        let near: [String]
        let text: String
    }

    private static let activities: [Activity] = [
        Activity(emote: .rest, near: ["sofa", "armchair", "fireplace", "cushions", "stool"], text: "relaxing with a coffee"),
        Activity(emote: .study, near: ["desk", "bookshelf", "lamp"], text: "reading"),
        Activity(emote: .think, near: ["aquarium", "starmap", "painting", "fern"], text: "daydreaming"),
        Activity(emote: .idle, near: ["recordplayer", "piano", "arcade", "clock", "table", "stove"], text: "hanging out"),
        Activity(emote: .stretch, near: ["rug", "petbed"], text: "stretching"),
        Activity(emote: .wave, near: [], text: "waving at you")
    ]

    static func step(at date: Date) -> Int { Int(date.timeIntervalSinceReferenceDate / period) }

    static func spot(in home: HomeState, at date: Date, step: Int, allDone: Bool,
                     calendar: Calendar = .current) -> HouseSpot {
        let hour = calendar.component(.hour, from: date)
        if hour < 6 || hour >= 23 {
            if let bed = home.placements.first(where: { $0.decorID == "bed" }) {
                return HouseSpot(emote: .sleep, column: Double(bed.column) + 1, row: Double(bed.row), bed: bed.id,
                                 activity: "asleep in bed")
            }
            let tile = freeTile(in: home, near: [])
            return HouseSpot(emote: .sleep, column: tile.0, row: tile.1, activity: "dozing off")
        }
        var list = activities
        if allDone {
            list.insert(Activity(emote: .cheer, near: [], text: "celebrating a finished day"), at: 0)
        }
        let activity = list[((step % list.count) + list.count) % list.count]
        let tile = freeTile(in: home, near: activity.near, seed: step)
        return HouseSpot(emote: activity.emote, column: tile.0, row: tile.1, activity: activity.text)
    }

    /// A free tile next to one of the named pieces, else any free tile toward the front, else the open floor in front.
    private static func freeTile(in home: HomeState, near ids: [String], seed: Int = 0) -> (Double, Double) {
        let layout = home.layout
        func free(_ column: Int, _ row: Int) -> Bool {
            column >= 0 && column < layout.columns && row >= 0 && row < layout.rows && home.occupant(column: column, row: row) == nil
        }
        let pieces = home.placements.filter { ids.contains($0.decorID) }.sorted { ($0.row, $0.column) > ($1.row, $1.column) }
        if !pieces.isEmpty {
            let start = ((seed % pieces.count) + pieces.count) % pieces.count
            for index in 0..<pieces.count {
                let piece = pieces[(start + index) % pieces.count]
                let width = HomeDecor.find(piece.decorID)?.width ?? 1
                for (column, row) in [(piece.column + width, piece.row), (piece.column - 1, piece.row),
                                      (piece.column, piece.row + 1)] where free(column, row) {
                    return (Double(column) + 0.5, Double(row))
                }
            }
        }
        var open: [(Int, Int)] = []
        for row in 0..<layout.rows {
            for column in 0..<layout.columns where free(column, row) { open.append((column, row)) }
        }
        if !open.isEmpty {
            let last = open.map { $0.1 }.max()
            let front = open.filter { $0.1 == last }
            let pick = front[((seed % front.count) + front.count) % front.count]
            return (Double(pick.0) + 0.5, Double(pick.1))
        }
        return (Double(layout.columns) / 2, Double(layout.rows) - 0.4)
    }
}

/// The home drawn as a cutaway room with its furniture, the sky outside and the character living in it.
struct HouseView: View {
    let home: HomeState
    let appearance: Appearance
    var allDone = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage("rpg.animations") private var animations = true

    var body: some View {
        let still = systemReduceMotion || !animations
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still)) { context in
            let moment = Self.moment(home: home, at: context.date, allDone: allDone, still: still)
            VStack(alignment: .leading, spacing: 6) {
                HouseScene(home: home, appearance: appearance, spot: moment.spot, date: context.date, bob: moment.bob)
                Text("Your character is \(moment.spot.activity).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.summary(home) + " Your character is \(moment.spot.activity).")
        }
    }

    /// The character's spot at a moment, walking between activities for a moment after each change.
    static func moment(home: HomeState, at date: Date, allDone: Bool, still: Bool) -> (spot: HouseSpot, bob: Double) {
        let step = HouseLife.step(at: date)
        var spot = HouseLife.spot(in: home, at: date, step: step, allDone: allDone)
        if still { return (spot, 0) }
        let elapsed = date.timeIntervalSinceReferenceDate - Double(step) * HouseLife.period
        let before = HouseLife.spot(in: home, at: date.addingTimeInterval(-HouseLife.period), step: step - 1, allDone: allDone)
        if elapsed < HouseLife.walk, spot.bed == nil, before.bed == nil,
           before.column != spot.column || before.row != spot.row {
            let progress = elapsed / HouseLife.walk
            let eased = progress * progress * (3 - 2 * progress)
            spot.column = before.column + (spot.column - before.column) * eased
            spot.row = before.row + (spot.row - before.row) * eased
            spot.emote = .idle
            return (spot, -abs(sin(elapsed * 9)) * 2.5)
        }
        return (spot, sin(date.timeIntervalSinceReferenceDate * 2) * 0.6)
    }

    static func summary(_ home: HomeState) -> String {
        let names = home.placements.compactMap { HomeDecor.find($0.decorID)?.name }
        let list = names.isEmpty ? "no furniture yet" : ListFormatter.localizedString(byJoining: names)
        return "\(home.layout.name) with \(list)."
    }
}

/// Draws the room. Coordinates are in a 340 × 300 scene scaled to the available width.
struct HouseScene: View {
    let home: HomeState
    let appearance: Appearance
    var spot: HouseSpot?
    var date: Date = .now
    var bob: Double = 0

    static let width = 340.0, height = 300.0
    static let unit = 48.0, depth = 28.0, ground = 274.0
    static let figure = 84.0

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / Self.width
            Canvas { context, _ in
                draw(in: context, scale: scale)
            } symbols: {
                WidgetCharacterFigure(appearance: appearance, emote: spot?.emote ?? .idle, monochrome: false)
                    .frame(width: Self.figure * scale, height: Self.figure * scale)
                    .tag(0)
            }
        }
        .aspectRatio(Self.width / Self.height, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityHidden(true)
    }

    // MARK: Layout

    private var layout: HomeTier { home.layout }
    private var left: Double { Self.width / 2 - Double(layout.columns) * Self.unit / 2 }
    private var right: Double { left + Double(layout.columns) * Self.unit }
    private var floorTop: Double { Self.ground - Double(layout.rows) * Self.depth }
    private var wallTop: Double { floorTop - [96.0, 104, 112, 120, 128][max(0, min(4, home.tier - 1))] }
    private func baseline(_ row: Double) -> Double { floorTop + (row + 0.78) * Self.depth }
    private func centerX(_ column: Double) -> Double { left + column * Self.unit }

    private var hour: Int { Calendar.current.component(.hour, from: date) }
    private var night: Bool { hour < 6 || hour >= 20 }

    private func draw(in context: GraphicsContext, scale: Double) {
        var g = context
        g.scaleBy(x: scale, y: scale)
        drawOutside(&g)
        drawRoom(&g)
        // Rugs lie flat, so they go under everything else.
        for placement in home.placements where placement.decorID == "rug" { drawPlacement(placement, &g) }
        let sorted = home.placements.filter { $0.decorID != "rug" }.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        var drewCharacter = spot == nil
        for placement in sorted {
            if !drewCharacter, let spot, spot.bed == nil, spot.row < Double(placement.row) {
                drawCharacter(spot, context: context, scale: scale)
                drewCharacter = true
            }
            if let spot, spot.bed == placement.id {
                drawBed(at: placement, &g, part: .frame)
                drawLying(at: placement, context: context, scale: scale)
                drawBed(at: placement, &g, part: .quilt)
                drewCharacter = true
            } else {
                drawPlacement(placement, &g)
            }
        }
        if !drewCharacter, let spot { drawCharacter(spot, context: context, scale: scale) }
        drawFront(&g)
    }

    private func drawCharacter(_ spot: HouseSpot, context: GraphicsContext, scale: Double) {
        guard let symbol = context.resolveSymbol(id: 0) else { return }
        let x = centerX(spot.column), y = baseline(spot.row) + 4 + bob
        var shadow = context
        shadow.scaleBy(x: scale, y: scale)
        shadow.fill(Path(ellipseIn: CGRect(x: x - 13, y: y - 6, width: 26, height: 7)), with: .color(.black.opacity(0.15)))
        context.draw(symbol, at: CGPoint(x: x * scale, y: y * scale), anchor: .bottom)
    }

    private func drawLying(at bed: HomePlacement, context: GraphicsContext, scale: Double) {
        guard let symbol = context.resolveSymbol(id: 0) else { return }
        let x = centerX(Double(bed.column) + 1) - 2, y = baseline(Double(bed.row)) - 36
        var lying = context
        lying.translateBy(x: x * scale, y: y * scale)
        lying.rotate(by: .degrees(-90))
        lying.draw(symbol, at: .zero, anchor: .center)
    }

    // MARK: Outside

    private func drawOutside(_ g: inout GraphicsContext) {
        let sky: [Color]
        switch hour {
        case 6..<11: sky = [rgb(0.55, 0.75, 0.93), rgb(0.98, 0.86, 0.72)]
        case 11..<17: sky = [rgb(0.38, 0.65, 0.93), rgb(0.72, 0.86, 0.97)]
        case 17..<20: sky = [rgb(0.45, 0.42, 0.70), rgb(0.98, 0.64, 0.45)]
        default: sky = [rgb(0.07, 0.09, 0.22), rgb(0.20, 0.22, 0.42)]
        }
        let all = CGRect(x: 0, y: 0, width: Self.width, height: Self.height)
        g.fill(Path(all), with: .linearGradient(Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: 220)))
        if night {
            for (x, y) in [(24.0, 30.0), (60, 16), (300, 24), (318, 60), (40, 80), (280, 96), (150, 12), (200, 20)] {
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.4, height: 2.4)), with: .color(.white.opacity(0.85)))
            }
            g.fill(Path(ellipseIn: CGRect(x: 286, y: 16, width: 26, height: 26)), with: .color(rgb(0.96, 0.94, 0.82)))
            g.fill(Path(ellipseIn: CGRect(x: 294, y: 12, width: 24, height: 24)), with: .color(sky[0]))
        } else {
            g.fill(Path(ellipseIn: CGRect(x: 280, y: 16, width: 30, height: 30)), with: .color(rgb(1, 0.84, 0.36)))
            for (x, y) in [(30.0, 40.0), (230, 26)] {
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 40, height: 14)), with: .color(.white.opacity(0.8)))
                g.fill(Path(ellipseIn: CGRect(x: x + 10, y: y - 7, width: 22, height: 16)), with: .color(.white.opacity(0.8)))
            }
        }
        let shade = night ? 0.45 : 1.0
        g.fill(Path(ellipseIn: CGRect(x: -80, y: 178, width: 260, height: 120)), with: .color(rgb(0.42 * shade, 0.66 * shade, 0.40 * shade)))
        g.fill(Path(ellipseIn: CGRect(x: 160, y: 184, width: 280, height: 120)), with: .color(rgb(0.36 * shade, 0.60 * shade, 0.36 * shade)))
        g.fill(Path(CGRect(x: 0, y: Self.ground - 4, width: Self.width, height: Self.height)),
               with: .color(rgb(0.40 * shade, 0.64 * shade, 0.36 * shade)))
    }

    // MARK: Room

    private func drawRoom(_ g: inout GraphicsContext) {
        let wallRect = CGRect(x: left, y: wallTop, width: right - left, height: floorTop - wallTop)
        switch home.tier {
        case 1:
            drawTent(&g)
            return
        case 2:
            drawRoof(&g, color: rgb(0.45, 0.28, 0.18), height: 30)
            fill(&g, wallRect, rgb(0.62, 0.42, 0.26))
            var y = wallTop
            var odd = false
            while y < floorTop {
                fill(&g, CGRect(x: left, y: y, width: right - left, height: 11), odd ? rgb(0.58, 0.38, 0.23) : rgb(0.66, 0.46, 0.29))
                g.fill(Path(CGRect(x: left, y: y + 10, width: right - left, height: 1)), with: .color(rgb(0.44, 0.27, 0.16)))
                y += 11
                odd.toggle()
            }
            drawWindow(&g, CGRect(x: Self.width / 2 - 22, y: wallTop + 24, width: 44, height: 36), frame: rgb(0.40, 0.24, 0.14))
        case 3:
            drawRoof(&g, color: rgb(0.66, 0.30, 0.22), height: 34)
            fill(&g, wallRect, rgb(0.95, 0.90, 0.80))
            let beam = rgb(0.46, 0.30, 0.18)
            for x in stride(from: left, through: right, by: Self.unit * 2) {
                fill(&g, CGRect(x: min(x, right - 6), y: wallTop, width: 6, height: floorTop - wallTop), beam)
            }
            fill(&g, CGRect(x: left, y: wallTop + 66, width: right - left, height: 5), beam)
            for x in [left + 34, right - 78] {
                drawWindow(&g, CGRect(x: x, y: wallTop + 16, width: 44, height: 40), frame: beam)
            }
        case 4:
            drawRoof(&g, color: rgb(0.30, 0.36, 0.42), height: 36)
            fill(&g, wallRect, rgb(0.70, 0.50, 0.32))
            for x in stride(from: left, to: right, by: 12) {
                fill(&g, CGRect(x: x, y: wallTop, width: 1, height: floorTop - wallTop), rgb(0.56, 0.38, 0.23))
            }
            let stoneTop = floorTop - 44
            fill(&g, CGRect(x: left, y: stoneTop, width: right - left, height: 44), rgb(0.62, 0.62, 0.60))
            var row = 0
            for y in stride(from: stoneTop, to: floorTop, by: 11) {
                let offset = row % 2 == 0 ? 0.0 : 11
                for x in stride(from: left - offset, to: right, by: 22) {
                    let stone = CGRect(x: max(left, x) + 1, y: y + 1, width: min(20, right - max(left, x) - 2), height: 9)
                    if stone.width > 0 { g.fill(Path(roundedRect: stone, cornerRadius: 2), with: .color(rgb(0.70, 0.70, 0.68))) }
                }
                row += 1
            }
            drawWindow(&g, CGRect(x: Self.width / 2 - 40, y: wallTop + 18, width: 80, height: 46), frame: rgb(0.36, 0.22, 0.12))
            drawHangingLight(&g, x: left + 40)
            drawHangingLight(&g, x: right - 40)
        default:
            drawRoof(&g, color: rgb(0.24, 0.30, 0.40), height: 30)
            fill(&g, wallRect, rgb(0.78, 0.84, 0.90))
            for x in stride(from: left + 6, to: right, by: 16) {
                fill(&g, CGRect(x: x, y: wallTop, width: 6, height: floorTop - wallTop), rgb(0.74, 0.80, 0.88))
            }
            fill(&g, CGRect(x: left, y: floorTop - 36, width: right - left, height: 36), rgb(0.96, 0.95, 0.92))
            for x in stride(from: left + 8, to: right - 20, by: 32) {
                g.stroke(Path(CGRect(x: x, y: floorTop - 30, width: 24, height: 24)), with: .color(rgb(0.86, 0.84, 0.80)), lineWidth: 1.2)
            }
            fill(&g, CGRect(x: left, y: wallTop, width: right - left, height: 6), rgb(0.96, 0.95, 0.92))
            for x in [left + 30, Self.width / 2 - 20, right - 70] {
                drawWindow(&g, CGRect(x: x, y: wallTop + 22, width: 40, height: 50), frame: rgb(0.96, 0.95, 0.92), arched: true)
            }
            drawChandelier(&g)
        }
        drawFloor(&g)
        let post = rgb(0.36, 0.22, 0.14)
        fill(&g, CGRect(x: left - 6, y: wallTop, width: 6, height: Self.ground - wallTop), post)
        fill(&g, CGRect(x: right, y: wallTop, width: 6, height: Self.ground - wallTop), post)
    }

    private func drawTent(_ g: inout GraphicsContext) {
        let apex = CGPoint(x: Self.width / 2, y: wallTop - 10)
        g.fill(polygon([CGPoint(x: left - 18, y: Self.ground), apex, CGPoint(x: right + 18, y: Self.ground)]),
               with: .color(rgb(0.36, 0.52, 0.34)))
        g.fill(polygon([CGPoint(x: left, y: floorTop), CGPoint(x: Self.width / 2, y: wallTop + 6), CGPoint(x: right, y: floorTop)]),
               with: .color(rgb(0.52, 0.66, 0.42)))
        g.fill(polygon([CGPoint(x: Self.width / 2 - 1.5, y: wallTop + 6), CGPoint(x: Self.width / 2 + 1.5, y: wallTop + 6),
                        CGPoint(x: Self.width / 2 + 1.5, y: floorTop), CGPoint(x: Self.width / 2 - 1.5, y: floorTop)]),
               with: .color(rgb(0.44, 0.56, 0.36)))
        let mat = CGRect(x: left, y: floorTop, width: right - left, height: Self.ground - floorTop)
        fill(&g, mat, rgb(0.80, 0.68, 0.48))
        for y in stride(from: floorTop + 6, to: Self.ground, by: 8) {
            fill(&g, CGRect(x: left, y: y, width: right - left, height: 1.5), rgb(0.72, 0.58, 0.40))
        }
        // Open flaps at the front.
        g.fill(polygon([CGPoint(x: left - 18, y: Self.ground), CGPoint(x: left + 12, y: floorTop - 30), CGPoint(x: left + 4, y: Self.ground)]),
               with: .color(rgb(0.30, 0.45, 0.29)))
        g.fill(polygon([CGPoint(x: right + 18, y: Self.ground), CGPoint(x: right - 12, y: floorTop - 30), CGPoint(x: right - 4, y: Self.ground)]),
               with: .color(rgb(0.30, 0.45, 0.29)))
        if night {
            g.fill(Path(ellipseIn: CGRect(x: Self.width / 2 - 30, y: floorTop - 70, width: 60, height: 60)),
                   with: .color(rgb(1, 0.85, 0.5).opacity(0.18)))
            fill(&g, CGRect(x: Self.width / 2 - 4, y: floorTop - 50, width: 8, height: 10), rgb(1, 0.80, 0.40))
        }
    }

    private func drawRoof(_ g: inout GraphicsContext, color: Color, height: Double) {
        g.fill(polygon([CGPoint(x: left - 18, y: wallTop + 2), CGPoint(x: Self.width / 2, y: wallTop - height),
                        CGPoint(x: right + 18, y: wallTop + 2)]), with: .color(color))
        g.fill(polygon([CGPoint(x: left - 18, y: wallTop + 2), CGPoint(x: right + 18, y: wallTop + 2),
                        CGPoint(x: right + 18, y: wallTop + 6), CGPoint(x: left - 18, y: wallTop + 6)]),
               with: .color(.black.opacity(0.25)))
        if home.tier >= 3 {
            fill(&g, CGRect(x: right - 50, y: wallTop - height + 4, width: 14, height: height - 4), rgb(0.55, 0.32, 0.26))
            if !night || home.tier >= 4 {
                g.fill(Path(ellipseIn: CGRect(x: right - 50, y: wallTop - height - 8, width: 10, height: 8)),
                       with: .color(.white.opacity(0.5)))
                g.fill(Path(ellipseIn: CGRect(x: right - 44, y: wallTop - height - 18, width: 12, height: 9)),
                       with: .color(.white.opacity(0.35)))
            }
        }
    }

    private func drawWindow(_ g: inout GraphicsContext, _ rect: CGRect, frame: Color, arched: Bool = false) {
        let glass: Path
        if arched {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.width / 2))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + rect.width / 2), radius: rect.width / 2,
                        startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
            glass = path
        } else {
            glass = Path(rect)
        }
        let sky: Color = night ? rgb(0.10, 0.12, 0.28) : (hour >= 17 ? rgb(0.98, 0.70, 0.50) : rgb(0.62, 0.82, 0.97))
        g.fill(glass, with: .color(sky))
        if night {
            g.fill(Path(ellipseIn: CGRect(x: rect.maxX - 14, y: rect.minY + (arched ? 14 : 6), width: 7, height: 7)),
                   with: .color(rgb(0.96, 0.94, 0.82)))
        } else {
            g.fill(Path(ellipseIn: CGRect(x: rect.minX - 6, y: rect.maxY - 12, width: rect.width * 0.8, height: 22)),
                   with: .color(rgb(0.45, 0.68, 0.42)))
        }
        g.stroke(glass, with: .color(frame), lineWidth: 4)
        g.fill(Path(CGRect(x: rect.midX - 1.5, y: rect.minY + (arched ? 4 : 0), width: 3, height: rect.height - (arched ? 4 : 0))),
               with: .color(frame))
        g.fill(Path(CGRect(x: rect.minX, y: rect.midY + (arched ? 6 : 0), width: rect.width, height: 3)), with: .color(frame))
        fill(&g, CGRect(x: rect.minX - 5, y: rect.maxY, width: rect.width + 10, height: 4), frame)
    }

    private func drawHangingLight(_ g: inout GraphicsContext, x: Double) {
        fill(&g, CGRect(x: x - 0.75, y: wallTop, width: 1.5, height: 22), rgb(0.25, 0.20, 0.16))
        g.fill(Path(ellipseIn: CGRect(x: x - 16, y: wallTop + 14, width: 32, height: 32)), with: .color(rgb(1, 0.85, 0.45).opacity(night ? 0.35 : 0.15)))
        fill(&g, CGRect(x: x - 6, y: wallTop + 22, width: 12, height: 14), rgb(1, 0.82, 0.42))
        g.fill(polygon([CGPoint(x: x - 8, y: wallTop + 22), CGPoint(x: x + 8, y: wallTop + 22), CGPoint(x: x, y: wallTop + 16)]),
               with: .color(rgb(0.25, 0.20, 0.16)))
    }

    private func drawChandelier(_ g: inout GraphicsContext) {
        let x = Self.width / 2
        fill(&g, CGRect(x: x - 0.75, y: wallTop + 6, width: 1.5, height: 14), rgb(0.70, 0.56, 0.24))
        g.fill(Path(ellipseIn: CGRect(x: x - 34, y: wallTop + 2, width: 68, height: 40)), with: .color(rgb(1, 0.88, 0.5).opacity(night ? 0.3 : 0.12)))
        fill(&g, CGRect(x: x - 22, y: wallTop + 20, width: 44, height: 3), rgb(0.78, 0.62, 0.26))
        for offset in [-20.0, -7, 7, 20] {
            fill(&g, CGRect(x: x + offset - 1.5, y: wallTop + 14, width: 3, height: 6), rgb(0.98, 0.96, 0.90))
            g.fill(Path(ellipseIn: CGRect(x: x + offset - 2, y: wallTop + 9, width: 4, height: 5)), with: .color(rgb(1, 0.80, 0.30)))
        }
    }

    private func drawFloor(_ g: inout GraphicsContext) {
        let wood: (Color, Color)
        switch home.tier {
        case 2: wood = (rgb(0.56, 0.38, 0.24), rgb(0.48, 0.31, 0.19))
        case 3: wood = (rgb(0.74, 0.54, 0.34), rgb(0.64, 0.45, 0.27))
        case 4: wood = (rgb(0.50, 0.32, 0.20), rgb(0.42, 0.26, 0.16))
        default: wood = (rgb(0.78, 0.62, 0.42), rgb(0.66, 0.50, 0.32))
        }
        let floor = CGRect(x: left, y: floorTop, width: right - left, height: Self.ground - floorTop)
        fill(&g, floor, wood.0)
        if home.tier >= 5 {
            for row in 0..<layout.rows {
                for column in 0..<(layout.columns * 2) where (row + column) % 2 == 0 {
                    fill(&g, CGRect(x: left + Double(column) * Self.unit / 2, y: floorTop + Double(row) * Self.depth,
                                    width: Self.unit / 2, height: Self.depth), wood.1)
                }
            }
        } else {
            for row in 0...layout.rows {
                fill(&g, CGRect(x: left, y: floorTop + Double(row) * Self.depth - 0.5, width: right - left, height: 1), wood.1)
            }
            for row in 0..<layout.rows {
                let offset = row % 2 == 0 ? 0.0 : Self.unit / 2
                for x in stride(from: left + offset + Self.unit / 2, to: right, by: Self.unit) {
                    fill(&g, CGRect(x: x, y: floorTop + Double(row) * Self.depth, width: 1, height: Self.depth), wood.1)
                }
            }
        }
        // A soft shadow where the floor meets the wall.
        g.fill(Path(CGRect(x: left, y: floorTop, width: right - left, height: 5)), with: .color(.black.opacity(0.12)))
    }

    private func drawFront(_ g: inout GraphicsContext) {
        if home.tier == 1 { return }
        fill(&g, CGRect(x: left - 8, y: Self.ground, width: right - left + 16, height: 7), rgb(0.48, 0.44, 0.40))
        fill(&g, CGRect(x: left - 8, y: Self.ground, width: right - left + 16, height: 2), rgb(0.60, 0.56, 0.52))
    }

    // MARK: Furniture

    private enum BedPart { case all, frame, quilt }

    private func drawPlacement(_ placement: HomePlacement, _ g: inout GraphicsContext) {
        let width = Double(HomeDecor.find(placement.decorID)?.width ?? 1)
        let x = centerX(Double(placement.column) + width / 2)
        let y = baseline(Double(placement.row))
        // A contact shadow grounds each piece.
        if placement.decorID != "rug" {
            g.fill(Path(ellipseIn: CGRect(x: x - width * 20, y: y - 4, width: width * 40, height: 7)), with: .color(.black.opacity(0.12)))
        }
        switch placement.decorID {
        case "fern": drawFern(&g, x, y)
        case "rug": drawRug(&g, x, y)
        case "lamp": drawLamp(&g, x, y)
        case "chest": drawChest(&g, x, y)
        case "armchair": drawArmchair(&g, x, y)
        case "bed": drawBed(at: placement, &g, part: .all)
        case "bookshelf": drawBookshelf(&g, x, y)
        case "painting": drawEasel(&g, x, y)
        case "fireplace": drawFireplace(&g, x, y)
        case "desk": drawDesk(&g, x, y)
        case "trophy": drawTrophy(&g, x, y)
        case "petbed": drawPetBed(&g, x, y)
        case "lanternpost": drawLanternPost(&g, x, y)
        case "starmap": drawStarMap(&g, x, y)
        case "stool": drawStool(&g, x, y)
        case "cushions": drawCushions(&g, x, y)
        case "table": drawTable(&g, x, y)
        case "recordplayer": drawRecordPlayer(&g, x, y)
        case "clock": drawClock(&g, x, y)
        case "sofa": drawSofa(&g, x, y)
        case "stove": drawStove(&g, x, y)
        case "aquarium": drawAquarium(&g, x, y)
        case "arcade": drawArcade(&g, x, y)
        case "piano": drawPiano(&g, x, y)
        default: break
        }
    }

    private func drawFern(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        for (angle, length, tone) in [(-62.0, 22.0, 0.0), (62, 22, 0), (-34, 28, 1), (34, 28, 1), (-10, 32, 0), (12, 30, 1)] {
            let radians = angle * .pi / 180
            let tip = CGPoint(x: x + sin(radians) * length, y: y - 16 - cos(radians) * length)
            let side = CGPoint(x: cos(radians) * 4, y: sin(radians) * 4)
            let mid = CGPoint(x: x + sin(radians) * length * 0.5, y: y - 16 - cos(radians) * length * 0.5)
            g.fill(polygon([CGPoint(x: x, y: y - 15), CGPoint(x: mid.x + side.x, y: mid.y + side.y), tip,
                            CGPoint(x: mid.x - side.x, y: mid.y - side.y)]),
                   with: .color(tone == 0 ? rgb(0.24, 0.52, 0.28) : rgb(0.34, 0.64, 0.34)))
        }
        g.fill(polygon([CGPoint(x: x - 9, y: y), CGPoint(x: x + 9, y: y), CGPoint(x: x + 11, y: y - 15), CGPoint(x: x - 11, y: y - 15)]),
               with: .color(rgb(0.76, 0.42, 0.28)))
        fill(&g, CGRect(x: x - 12, y: y - 18, width: 24, height: 4), rgb(0.66, 0.34, 0.22))
    }

    private func drawRug(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let outer = CGRect(x: x - 44, y: y - 14, width: 88, height: 20)
        g.fill(Path(ellipseIn: outer), with: .color(rgb(0.72, 0.28, 0.24)))
        g.stroke(Path(ellipseIn: outer.insetBy(dx: 6, dy: 3)), with: .color(rgb(0.96, 0.80, 0.46)), lineWidth: 1.5)
        g.fill(Path(ellipseIn: outer.insetBy(dx: 22, dy: 6.5)), with: .color(rgb(0.86, 0.44, 0.34)))
    }

    private func drawLamp(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        g.fill(Path(ellipseIn: CGRect(x: x - 22, y: y - 82, width: 44, height: 40)), with: .color(rgb(1, 0.86, 0.5).opacity(night ? 0.4 : 0.15)))
        g.fill(Path(ellipseIn: CGRect(x: x - 8, y: y - 4, width: 16, height: 5)), with: .color(rgb(0.25, 0.20, 0.16)))
        fill(&g, CGRect(x: x - 1.5, y: y - 60, width: 3, height: 58), rgb(0.25, 0.20, 0.16))
        g.fill(polygon([CGPoint(x: x - 13, y: y - 58), CGPoint(x: x + 13, y: y - 58), CGPoint(x: x + 8, y: y - 76), CGPoint(x: x - 8, y: y - 76)]),
               with: .color(rgb(0.96, 0.78, 0.36)))
    }

    private func drawChest(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        fill(&g, CGRect(x: x - 17, y: y - 24, width: 34, height: 24), rgb(0.56, 0.36, 0.22))
        g.fill(Path(roundedRect: CGRect(x: x - 18, y: y - 32, width: 36, height: 10), cornerRadius: 4), with: .color(rgb(0.48, 0.30, 0.18)))
        for dx in [-12.0, 9] { fill(&g, CGRect(x: x + dx, y: y - 32, width: 3, height: 32), rgb(0.40, 0.40, 0.42)) }
        fill(&g, CGRect(x: x - 3, y: y - 25, width: 6, height: 7), rgb(0.92, 0.74, 0.30))
    }

    private func drawArmchair(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let main = rgb(0.52, 0.36, 0.70), light = rgb(0.64, 0.48, 0.82)
        for dx in [-17.0, 14] { fill(&g, CGRect(x: x + dx, y: y - 5, width: 3, height: 5), rgb(0.30, 0.20, 0.14)) }
        g.fill(Path(roundedRect: CGRect(x: x - 17, y: y - 50, width: 34, height: 32), cornerRadius: 8), with: .color(main))
        g.fill(Path(roundedRect: CGRect(x: x - 18, y: y - 22, width: 36, height: 17), cornerRadius: 4), with: .color(light))
        for dx in [-23.0, 15] {
            g.fill(Path(roundedRect: CGRect(x: x + dx, y: y - 32, width: 8, height: 27), cornerRadius: 4), with: .color(main))
        }
    }

    private func drawBed(at placement: HomePlacement, _ g: inout GraphicsContext, part: BedPart) {
        let x = centerX(Double(placement.column) + 1), y = baseline(Double(placement.row))
        let wood = rgb(0.48, 0.30, 0.18)
        if part != .quilt {
            if part == .all {
                g.fill(Path(ellipseIn: CGRect(x: x - 40, y: y - 4, width: 80, height: 7)), with: .color(.black.opacity(0.12)))
            }
            g.fill(Path(roundedRect: CGRect(x: x - 46, y: y - 50, width: 9, height: 50), cornerRadius: 3), with: .color(wood))
            fill(&g, CGRect(x: x + 37, y: y - 30, width: 8, height: 30), wood)
            fill(&g, CGRect(x: x - 40, y: y - 20, width: 80, height: 12), wood)
            g.fill(Path(roundedRect: CGRect(x: x - 40, y: y - 30, width: 78, height: 11), cornerRadius: 3), with: .color(rgb(0.95, 0.94, 0.90)))
            g.fill(Path(roundedRect: CGRect(x: x - 38, y: y - 39, width: 20, height: 10), cornerRadius: 4), with: .color(.white))
        }
        if part != .frame {
            let quilt = part == .quilt ? CGRect(x: x - 14, y: y - 36, width: 54, height: 20) : CGRect(x: x - 16, y: y - 33, width: 56, height: 17)
            g.fill(Path(roundedRect: quilt, cornerRadius: 4), with: .color(rgb(0.34, 0.52, 0.80)))
            for dx in stride(from: quilt.minX + 9, to: quilt.maxX - 4, by: 12) {
                fill(&g, CGRect(x: dx, y: quilt.minY + 1, width: 3, height: quilt.height - 2), rgb(0.48, 0.64, 0.88))
            }
        }
    }

    private func drawBookshelf(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        fill(&g, CGRect(x: x - 38, y: y - 84, width: 76, height: 84), rgb(0.50, 0.32, 0.20))
        fill(&g, CGRect(x: x - 34, y: y - 80, width: 68, height: 76), rgb(0.34, 0.21, 0.13))
        let colors = [rgb(0.78, 0.30, 0.26), rgb(0.30, 0.50, 0.72), rgb(0.90, 0.72, 0.30), rgb(0.36, 0.58, 0.36), rgb(0.56, 0.40, 0.70)]
        for (shelf, top) in [y - 80, y - 54, y - 28].enumerated() {
            var bookX = x - 32
            var index = shelf * 2
            while bookX < x + 26 {
                let width = 5.0 + Double(index % 3)
                let height = 18.0 + Double((index * 7) % 5)
                fill(&g, CGRect(x: bookX, y: top + 24 - height, width: width, height: height), colors[index % colors.count])
                bookX += width + 1
                index += 1
                if index % 6 == 5 { bookX += 8 }
            }
            fill(&g, CGRect(x: x - 34, y: top + 24, width: 68, height: 3), rgb(0.50, 0.32, 0.20))
        }
    }

    private func drawEasel(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let wood = rgb(0.52, 0.34, 0.20)
        g.fill(polygon([CGPoint(x: x - 14, y: y), CGPoint(x: x - 11, y: y), CGPoint(x: x + 1, y: y - 70), CGPoint(x: x - 2, y: y - 70)]), with: .color(wood))
        g.fill(polygon([CGPoint(x: x + 14, y: y), CGPoint(x: x + 11, y: y), CGPoint(x: x - 1, y: y - 70), CGPoint(x: x + 2, y: y - 70)]), with: .color(wood))
        fill(&g, CGRect(x: x - 18, y: y - 66, width: 36, height: 30), rgb(0.86, 0.68, 0.30))
        fill(&g, CGRect(x: x - 15, y: y - 63, width: 30, height: 24), rgb(0.62, 0.82, 0.96))
        g.fill(Path(ellipseIn: CGRect(x: x - 20, y: y - 50, width: 30, height: 18)), with: .color(rgb(0.40, 0.66, 0.40)))
        g.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 52, width: 24, height: 18)), with: .color(rgb(0.32, 0.56, 0.34)))
        fill(&g, CGRect(x: x - 15, y: y - 42, width: 30, height: 3), rgb(0.40, 0.66, 0.40))
        fill(&g, CGRect(x: x - 18, y: y - 36, width: 36, height: 3), wood)
    }

    private func drawFireplace(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let flicker = sin(date.timeIntervalSinceReferenceDate * 7) * 2
        g.fill(Path(ellipseIn: CGRect(x: x - 40, y: y - 52, width: 80, height: 64)), with: .color(rgb(1, 0.6, 0.3).opacity(night ? 0.35 : 0.15)))
        fill(&g, CGRect(x: x - 36, y: y - 62, width: 72, height: 62), rgb(0.60, 0.58, 0.56))
        for (row, top) in stride(from: y - 62, to: y, by: 10).enumerated() {
            let offset = row % 2 == 0 ? 0.0 : 9
            for sx in stride(from: x - 36 - offset, to: x + 36, by: 18) {
                let rect = CGRect(x: max(x - 36, sx) + 1, y: top + 1, width: min(16, x + 36 - max(x - 36, sx) - 2), height: 8)
                if rect.width > 0 { g.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(rgb(0.68, 0.66, 0.64))) }
            }
        }
        fill(&g, CGRect(x: x - 42, y: y - 68, width: 84, height: 7), rgb(0.46, 0.28, 0.16))
        var opening = Path()
        opening.move(to: CGPoint(x: x - 20, y: y))
        opening.addLine(to: CGPoint(x: x - 20, y: y - 24))
        opening.addArc(center: CGPoint(x: x, y: y - 24), radius: 20, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        opening.addLine(to: CGPoint(x: x + 20, y: y))
        opening.closeSubpath()
        g.fill(opening, with: .color(rgb(0.16, 0.12, 0.10)))
        fill(&g, CGRect(x: x - 14, y: y - 6, width: 28, height: 5), rgb(0.42, 0.26, 0.14))
        g.fill(polygon([CGPoint(x: x - 13, y: y - 6), CGPoint(x: x - 6, y: y - 26 - flicker), CGPoint(x: x, y: y - 16),
                        CGPoint(x: x + 5, y: y - 30 + flicker), CGPoint(x: x + 13, y: y - 6)]), with: .color(rgb(0.96, 0.46, 0.18)))
        g.fill(polygon([CGPoint(x: x - 7, y: y - 6), CGPoint(x: x - 2, y: y - 18 + flicker), CGPoint(x: x + 3, y: y - 20 - flicker),
                        CGPoint(x: x + 8, y: y - 6)]), with: .color(rgb(1, 0.80, 0.30)))
    }

    private func drawDesk(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let wood = rgb(0.52, 0.33, 0.20)
        fill(&g, CGRect(x: x - 38, y: y - 36, width: 4, height: 36), wood)
        fill(&g, CGRect(x: x + 10, y: y - 36, width: 30, height: 36), rgb(0.46, 0.29, 0.17))
        for dy in [-30.0, -18] { fill(&g, CGRect(x: x + 22, y: y + dy, width: 6, height: 2), rgb(0.90, 0.74, 0.32)) }
        fill(&g, CGRect(x: x - 42, y: y - 42, width: 84, height: 6), wood)
        g.fill(polygon([CGPoint(x: x - 24, y: y - 42), CGPoint(x: x - 4, y: y - 42), CGPoint(x: x - 6, y: y - 48), CGPoint(x: x - 22, y: y - 48)]),
               with: .color(.white))
        fill(&g, CGRect(x: x - 14.5, y: y - 48, width: 1, height: 6), rgb(0.7, 0.7, 0.7))
        fill(&g, CGRect(x: x + 24, y: y - 54, width: 5, height: 12), rgb(0.98, 0.96, 0.88))
        g.fill(Path(ellipseIn: CGRect(x: x + 24, y: y - 61, width: 5, height: 7)), with: .color(rgb(1, 0.76, 0.28)))
    }

    private func drawTrophy(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        fill(&g, CGRect(x: x - 15, y: y - 46, width: 30, height: 46), rgb(0.40, 0.25, 0.15))
        fill(&g, CGRect(x: x - 12, y: y - 22, width: 24, height: 2), rgb(0.30, 0.18, 0.10))
        let gold = rgb(0.96, 0.76, 0.28)
        g.fill(polygon([CGPoint(x: x - 9, y: y - 70), CGPoint(x: x + 9, y: y - 70), CGPoint(x: x + 5, y: y - 58), CGPoint(x: x - 5, y: y - 58)]), with: .color(gold))
        g.stroke(Path(ellipseIn: CGRect(x: x - 14, y: y - 69, width: 8, height: 8)), with: .color(gold), lineWidth: 2)
        g.stroke(Path(ellipseIn: CGRect(x: x + 6, y: y - 69, width: 8, height: 8)), with: .color(gold), lineWidth: 2)
        fill(&g, CGRect(x: x - 1.5, y: y - 58, width: 3, height: 6), gold)
        fill(&g, CGRect(x: x - 7, y: y - 52, width: 14, height: 6), rgb(0.80, 0.60, 0.20))
        for dx in [-8.0, 3] {
            g.fill(Path(ellipseIn: CGRect(x: x + dx, y: y - 18, width: 6, height: 6)), with: .color(dx < 0 ? rgb(0.80, 0.80, 0.84) : rgb(0.80, 0.52, 0.30)))
        }
    }

    private func drawPetBed(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        g.fill(Path(ellipseIn: CGRect(x: x - 19, y: y - 15, width: 38, height: 16)), with: .color(rgb(0.80, 0.56, 0.36)))
        g.fill(Path(ellipseIn: CGRect(x: x - 13, y: y - 13, width: 26, height: 9)), with: .color(rgb(0.96, 0.86, 0.68)))
        let paw = rgb(0.80, 0.56, 0.36)
        g.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 10, width: 6, height: 4)), with: .color(paw))
        for dx in [-4.0, -1, 2] { g.fill(Path(ellipseIn: CGRect(x: x + dx, y: y - 13, width: 2.4, height: 2.4)), with: .color(paw)) }
    }

    private func drawLanternPost(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        g.fill(Path(ellipseIn: CGRect(x: x - 24, y: y - 108, width: 48, height: 44)), with: .color(rgb(1, 0.85, 0.45).opacity(night ? 0.45 : 0.18)))
        fill(&g, CGRect(x: x - 7, y: y - 6, width: 14, height: 6), rgb(0.22, 0.20, 0.20))
        fill(&g, CGRect(x: x - 2, y: y - 78, width: 4, height: 74), rgb(0.22, 0.20, 0.20))
        fill(&g, CGRect(x: x - 8, y: y - 96, width: 16, height: 18), rgb(1, 0.82, 0.40))
        g.stroke(Path(CGRect(x: x - 8, y: y - 96, width: 16, height: 18)), with: .color(rgb(0.22, 0.20, 0.20)), lineWidth: 2)
        g.fill(polygon([CGPoint(x: x - 11, y: y - 96), CGPoint(x: x + 11, y: y - 96), CGPoint(x: x, y: y - 105)]), with: .color(rgb(0.22, 0.20, 0.20)))
    }

    private func drawStarMap(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let wood = rgb(0.48, 0.30, 0.18)
        for dx in [-30.0, 26] { fill(&g, CGRect(x: x + dx, y: y - 34, width: 4, height: 34), wood) }
        let board = CGRect(x: x - 38, y: y - 76, width: 76, height: 44)
        fill(&g, board, rgb(0.86, 0.70, 0.32))
        fill(&g, board.insetBy(dx: 3, dy: 3), rgb(0.12, 0.14, 0.32))
        let stars = [CGPoint(x: x - 26, y: y - 64), CGPoint(x: x - 12, y: y - 52), CGPoint(x: x + 2, y: y - 66),
                     CGPoint(x: x + 16, y: y - 50), CGPoint(x: x + 28, y: y - 62)]
        var line = Path()
        line.addLines(stars)
        g.stroke(line, with: .color(rgb(0.80, 0.80, 0.95).opacity(0.6)), lineWidth: 0.8)
        for star in stars { g.fill(Path(ellipseIn: CGRect(x: star.x - 2, y: star.y - 2, width: 4, height: 4)), with: .color(rgb(1, 0.90, 0.56))) }
        g.fill(Path(ellipseIn: CGRect(x: x + 18, y: y - 44, width: 9, height: 9)), with: .color(rgb(0.86, 0.86, 0.96)))
    }

    private func drawStool(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let wood = rgb(0.58, 0.38, 0.22)
        g.fill(polygon([CGPoint(x: x - 10, y: y), CGPoint(x: x - 7, y: y), CGPoint(x: x - 4, y: y - 22), CGPoint(x: x - 7, y: y - 22)]), with: .color(wood))
        g.fill(polygon([CGPoint(x: x + 10, y: y), CGPoint(x: x + 7, y: y), CGPoint(x: x + 4, y: y - 22), CGPoint(x: x + 7, y: y - 22)]), with: .color(wood))
        fill(&g, CGRect(x: x - 7, y: y - 10, width: 14, height: 2), wood)
        g.fill(Path(roundedRect: CGRect(x: x - 12, y: y - 27, width: 24, height: 6), cornerRadius: 3), with: .color(rgb(0.66, 0.44, 0.26)))
    }

    private func drawCushions(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        g.fill(Path(roundedRect: CGRect(x: x - 17, y: y - 11, width: 34, height: 11), cornerRadius: 5), with: .color(rgb(0.80, 0.34, 0.30)))
        g.fill(Path(roundedRect: CGRect(x: x - 13, y: y - 20, width: 28, height: 10), cornerRadius: 5), with: .color(rgb(0.96, 0.74, 0.32)))
        g.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 17, width: 4, height: 4)), with: .color(rgb(0.84, 0.60, 0.22)))
    }

    private func drawTable(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let wood = rgb(0.56, 0.36, 0.22)
        for dx in [-36.0, 32] { fill(&g, CGRect(x: x + dx, y: y - 32, width: 4, height: 32), wood) }
        fill(&g, CGRect(x: x - 40, y: y - 36, width: 80, height: 6), rgb(0.64, 0.42, 0.26))
        g.fill(Path(ellipseIn: CGRect(x: x - 12, y: y - 44, width: 24, height: 9)), with: .color(rgb(0.92, 0.90, 0.86)))
        for (dx, color) in [(-6.0, rgb(0.86, 0.30, 0.26)), (0, rgb(0.96, 0.76, 0.28)), (5, rgb(0.44, 0.68, 0.32))] {
            g.fill(Path(ellipseIn: CGRect(x: x + dx - 3, y: y - 49, width: 7, height: 7)), with: .color(color))
        }
        fill(&g, CGRect(x: x + 22, y: y - 46, width: 5, height: 10), rgb(0.86, 0.90, 0.96).opacity(0.9))
    }

    private func drawRecordPlayer(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        fill(&g, CGRect(x: x - 17, y: y - 34, width: 34, height: 34), rgb(0.76, 0.54, 0.34))
        fill(&g, CGRect(x: x - 13, y: y - 28, width: 26, height: 22), rgb(0.66, 0.45, 0.27))
        fill(&g, CGRect(x: x - 18, y: y - 40, width: 36, height: 6), rgb(0.30, 0.24, 0.20))
        g.fill(Path(ellipseIn: CGRect(x: x - 12, y: y - 44, width: 22, height: 6)), with: .color(rgb(0.10, 0.10, 0.10)))
        g.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 42, width: 4, height: 2)), with: .color(rgb(0.86, 0.36, 0.30)))
        let lift = sin(date.timeIntervalSinceReferenceDate * 2) * 2
        for (dx, dy) in [(8.0, -56.0), (16, -64)] {
            g.fill(Path(ellipseIn: CGRect(x: x + dx, y: y + dy + lift, width: 5, height: 4)), with: .color(rgb(0.30, 0.24, 0.20)))
            fill(&g, CGRect(x: x + dx + 4, y: y + dy - 8 + lift, width: 1.2, height: 10), rgb(0.30, 0.24, 0.20))
        }
    }

    private func drawClock(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let wood = rgb(0.42, 0.26, 0.15)
        fill(&g, CGRect(x: x - 11, y: y - 84, width: 22, height: 84), wood)
        g.fill(polygon([CGPoint(x: x - 14, y: y - 84), CGPoint(x: x + 14, y: y - 84), CGPoint(x: x, y: y - 96)]), with: .color(wood))
        g.fill(Path(ellipseIn: CGRect(x: x - 9, y: y - 80, width: 18, height: 18)), with: .color(rgb(0.98, 0.95, 0.86)))
        let minutes = Double(Calendar.current.component(.minute, from: date))
        let hours = Double(hour % 12) + minutes / 60
        for (angle, length) in [(hours / 12 * 360, 4.5), (minutes / 60 * 360, 7.0)] {
            var hand = Path()
            hand.move(to: CGPoint(x: x, y: y - 71))
            hand.addLine(to: CGPoint(x: x + sin(angle * .pi / 180) * length, y: y - 71 - cos(angle * .pi / 180) * length))
            g.stroke(hand, with: .color(rgb(0.20, 0.16, 0.12)), lineWidth: 1.2)
        }
        fill(&g, CGRect(x: x - 7, y: y - 56, width: 14, height: 40), rgb(0.30, 0.18, 0.10))
        let swing = sin(date.timeIntervalSinceReferenceDate * .pi) * 3
        var rod = Path()
        rod.move(to: CGPoint(x: x, y: y - 54))
        rod.addLine(to: CGPoint(x: x + swing, y: y - 28))
        g.stroke(rod, with: .color(rgb(0.90, 0.72, 0.30)), lineWidth: 1)
        g.fill(Path(ellipseIn: CGRect(x: x + swing - 4, y: y - 30, width: 8, height: 8)), with: .color(rgb(0.94, 0.76, 0.32)))
    }

    private func drawSofa(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let main = rgb(0.32, 0.56, 0.44), light = rgb(0.42, 0.68, 0.54)
        for dx in [-38.0, 35] { fill(&g, CGRect(x: x + dx, y: y - 5, width: 3, height: 5), rgb(0.30, 0.20, 0.14)) }
        g.fill(Path(roundedRect: CGRect(x: x - 40, y: y - 46, width: 80, height: 28), cornerRadius: 8), with: .color(main))
        for dx in [-38.0, 1] {
            g.fill(Path(roundedRect: CGRect(x: x + dx, y: y - 22, width: 37, height: 17), cornerRadius: 4), with: .color(light))
        }
        for dx in [-46.0, 37] {
            g.fill(Path(roundedRect: CGRect(x: x + dx, y: y - 32, width: 9, height: 27), cornerRadius: 4), with: .color(main))
        }
        g.fill(Path(roundedRect: CGRect(x: x - 30, y: y - 36, width: 14, height: 14), cornerRadius: 3), with: .color(rgb(0.96, 0.76, 0.34)))
    }

    private func drawStove(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        fill(&g, CGRect(x: x - 42, y: y - 42, width: 84, height: 42), rgb(0.94, 0.92, 0.86))
        fill(&g, CGRect(x: x - 44, y: y - 46, width: 88, height: 5), rgb(0.40, 0.38, 0.36))
        fill(&g, CGRect(x: x - 4, y: y - 36, width: 40, height: 28), rgb(0.30, 0.30, 0.32))
        fill(&g, CGRect(x: x, y: y - 32, width: 32, height: 16), rgb(0.96, 0.60, 0.30).opacity(0.5))
        for dy in [-34.0, -24, -14] { fill(&g, CGRect(x: x - 36, y: y + dy, width: 26, height: 2), rgb(0.80, 0.78, 0.72)) }
        for dx in [-34.0, -26, -18] { g.fill(Path(ellipseIn: CGRect(x: x + dx, y: y - 41, width: 4, height: 4)), with: .color(rgb(0.30, 0.30, 0.32))) }
        fill(&g, CGRect(x: x + 6, y: y - 60, width: 24, height: 14), rgb(0.56, 0.58, 0.62))
        fill(&g, CGRect(x: x + 4, y: y - 62, width: 28, height: 3), rgb(0.44, 0.46, 0.50))
        for offset in [12.0, 22] {
            var steam = Path()
            steam.move(to: CGPoint(x: x + offset, y: y - 66))
            steam.addCurve(to: CGPoint(x: x + offset, y: y - 80), control1: CGPoint(x: x + offset + 4, y: y - 70),
                           control2: CGPoint(x: x + offset - 4, y: y - 76))
            g.stroke(steam, with: .color(.white.opacity(0.8)), lineWidth: 1.4)
        }
    }

    private func drawAquarium(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        fill(&g, CGRect(x: x - 17, y: y - 28, width: 34, height: 28), rgb(0.44, 0.28, 0.17))
        let tank = CGRect(x: x - 19, y: y - 60, width: 38, height: 32)
        fill(&g, tank, rgb(0.52, 0.78, 0.92))
        fill(&g, CGRect(x: tank.minX, y: tank.maxY - 5, width: tank.width, height: 5), rgb(0.92, 0.82, 0.58))
        for dx in [-12.0, 10] {
            g.fill(polygon([CGPoint(x: x + dx - 2, y: tank.maxY - 4), CGPoint(x: x + dx, y: tank.maxY - 22), CGPoint(x: x + dx + 2, y: tank.maxY - 4)]),
                   with: .color(rgb(0.26, 0.60, 0.34)))
        }
        let swim = sin(date.timeIntervalSinceReferenceDate * 0.8) * 8
        for (dx, dy, color) in [(swim, -46.0, rgb(0.98, 0.56, 0.22)), (-swim * 0.6 - 4, -38, rgb(0.98, 0.84, 0.30))] {
            g.fill(Path(ellipseIn: CGRect(x: x + dx - 5, y: y + dy - 3, width: 10, height: 6)), with: .color(color))
            g.fill(polygon([CGPoint(x: x + dx + 4, y: y + dy), CGPoint(x: x + dx + 9, y: y + dy - 4), CGPoint(x: x + dx + 9, y: y + dy + 4)]),
                   with: .color(color))
        }
        g.stroke(Path(tank), with: .color(rgb(0.30, 0.34, 0.38)), lineWidth: 2)
        fill(&g, CGRect(x: tank.minX + 3, y: tank.minY + 3, width: 3, height: 12), .white.opacity(0.5))
    }

    private func drawArcade(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let body = rgb(0.40, 0.28, 0.62)
        g.fill(polygon([CGPoint(x: x - 15, y: y), CGPoint(x: x + 15, y: y), CGPoint(x: x + 15, y: y - 84), CGPoint(x: x - 15, y: y - 84)]),
               with: .color(body))
        fill(&g, CGRect(x: x - 15, y: y - 88, width: 30, height: 9), rgb(0.96, 0.76, 0.30))
        fill(&g, CGRect(x: x - 11, y: y - 74, width: 22, height: 20), rgb(0.08, 0.10, 0.16))
        let blink = Int(date.timeIntervalSinceReferenceDate * 2) % 2 == 0
        fill(&g, CGRect(x: x - 7, y: y - 66, width: 4, height: 4), rgb(0.40, 0.90, 0.50))
        fill(&g, CGRect(x: x + 2, y: y - 70, width: 4, height: 4), blink ? rgb(0.98, 0.40, 0.40) : rgb(0.40, 0.70, 0.98))
        g.fill(polygon([CGPoint(x: x - 17, y: y - 46), CGPoint(x: x + 17, y: y - 46), CGPoint(x: x + 15, y: y - 54), CGPoint(x: x - 15, y: y - 54)]),
               with: .color(rgb(0.30, 0.20, 0.48)))
        g.fill(Path(ellipseIn: CGRect(x: x - 9, y: y - 53, width: 5, height: 5)), with: .color(rgb(0.90, 0.30, 0.30)))
        g.fill(Path(ellipseIn: CGRect(x: x + 3, y: y - 53, width: 5, height: 5)), with: .color(rgb(0.30, 0.60, 0.95)))
    }

    private func drawPiano(_ g: inout GraphicsContext, _ x: Double, _ y: Double) {
        let body = rgb(0.24, 0.15, 0.10)
        fill(&g, CGRect(x: x - 38, y: y - 70, width: 76, height: 70), body)
        fill(&g, CGRect(x: x - 40, y: y - 72, width: 80, height: 5), rgb(0.32, 0.20, 0.13))
        fill(&g, CGRect(x: x - 42, y: y - 40, width: 84, height: 8), rgb(0.96, 0.95, 0.92))
        for key in stride(from: x - 39, to: x + 38, by: 6) {
            if Int((key - x + 39) / 6) % 7 != 2 && Int((key - x + 39) / 6) % 7 != 6 {
                fill(&g, CGRect(x: key + 3.5, y: y - 40, width: 3, height: 5), rgb(0.10, 0.08, 0.06))
            }
        }
        fill(&g, CGRect(x: x - 14, y: y - 64, width: 28, height: 18), rgb(0.98, 0.96, 0.90))
        for dy in [-60.0, -55, -50] { fill(&g, CGRect(x: x - 10, y: y + dy, width: 20, height: 0.8), rgb(0.4, 0.4, 0.4)) }
        for dx in [-36.0, 32] { fill(&g, CGRect(x: x + dx, y: y - 32, width: 4, height: 32), rgb(0.32, 0.20, 0.13)) }
    }

    // MARK: Helpers

    private func fill(_ g: inout GraphicsContext, _ rect: CGRect, _ color: Color) {
        g.fill(Path(rect), with: .color(color))
    }

    private func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color { Color(red: red, green: green, blue: blue) }
}
