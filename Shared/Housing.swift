import Foundation

enum DecorUnlock: Equatable {
    case achievement(String)
    case region(String)
    case level(Int)
}

struct HomeDecor: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let color: String
    let width: Int
    let comfort: Int
    let price: Int?
    let unlock: DecorUnlock?

    var inventoryID: String { "decor-" + id }

    static let catalog: [HomeDecor] = [
        .init(id: "fern", name: "Potted Fern", icon: "leaf", color: "green", width: 1, comfort: 2, price: 30, unlock: nil),
        .init(id: "rug", name: "Woven Rug", icon: "rectangle.split.3x1", color: "red", width: 2, comfort: 3, price: 40, unlock: nil),
        .init(id: "lamp", name: "Reading Lamp", icon: "lamp.desk", color: "gold", width: 1, comfort: 2, price: 45, unlock: nil),
        .init(id: "chest", name: "Travel Chest", icon: "shippingbox", color: "brown", width: 1, comfort: 2, price: 80, unlock: nil),
        .init(id: "armchair", name: "Armchair", icon: "chair.lounge", color: "purple", width: 1, comfort: 4, price: 90, unlock: nil),
        .init(id: "bed", name: "Quilted Bed", icon: "bed.double", color: "blue", width: 2, comfort: 6, price: 100, unlock: nil),
        .init(id: "bookshelf", name: "Bookshelf", icon: "books.vertical", color: "brown", width: 2, comfort: 4, price: 120, unlock: nil),
        .init(id: "painting", name: "Meadow Painting", icon: "photo.artframe", color: "green", width: 1, comfort: 3, price: 150, unlock: nil),
        .init(id: "fireplace", name: "Stone Fireplace", icon: "fireplace", color: "red", width: 2, comfort: 8, price: 300, unlock: .level(10)),
        .init(id: "desk", name: "Scholar’s Desk", icon: "studentdesk", color: "brown", width: 2, comfort: 5, price: nil, unlock: .achievement("scholar")),
        .init(id: "trophy", name: "Trophy Shelf", icon: "trophy", color: "gold", width: 1, comfort: 4, price: nil, unlock: .achievement("boss")),
        .init(id: "petbed", name: "Companion Bed", icon: "pawprint", color: "honey", width: 1, comfort: 4, price: nil, unlock: .achievement("evolution")),
        .init(id: "lanternpost", name: "Vault Lantern", icon: "lamp.floor", color: "gold", width: 1, comfort: 5, price: nil, unlock: .region("vault")),
        .init(id: "starmap", name: "Star Map", icon: "map", color: "purple", width: 2, comfort: 7, price: nil, unlock: .region("summit")),
        .init(id: "stool", name: "Wooden Stool", icon: "chair", color: "brown", width: 1, comfort: 1, price: 20, unlock: nil),
        .init(id: "cushions", name: "Floor Cushions", icon: "square.on.square", color: "red", width: 1, comfort: 2, price: 25, unlock: nil),
        .init(id: "table", name: "Dining Table", icon: "table.furniture", color: "brown", width: 2, comfort: 4, price: 110, unlock: nil),
        .init(id: "recordplayer", name: "Record Player", icon: "music.note", color: "honey", width: 1, comfort: 3, price: 130, unlock: nil),
        .init(id: "clock", name: "Grandfather Clock", icon: "clock", color: "brown", width: 1, comfort: 4, price: 160, unlock: nil),
        .init(id: "sofa", name: "Cozy Sofa", icon: "sofa", color: "green", width: 2, comfort: 6, price: 180, unlock: nil),
        .init(id: "stove", name: "Kitchen Stove", icon: "frying.pan", color: "red", width: 2, comfort: 5, price: 200, unlock: nil),
        .init(id: "aquarium", name: "Aquarium", icon: "fish", color: "blue", width: 1, comfort: 5, price: 220, unlock: nil),
        .init(id: "arcade", name: "Arcade Cabinet", icon: "gamecontroller", color: "purple", width: 1, comfort: 6, price: 350, unlock: .level(20)),
        .init(id: "piano", name: "Upright Piano", icon: "pianokeys", color: "brown", width: 2, comfort: 8, price: 500, unlock: .level(25))
    ]

    static func find(_ id: String) -> HomeDecor? { catalog.first { $0.id == id } }
}

struct HomeTier: Identifiable, Equatable {
    let id: Int
    let name: String
    let columns: Int
    let rows: Int
    let price: Int
    let level: Int
    let comfort: Int

    var purchaseID: String { "home-tier-\(id)" }

    static let all: [HomeTier] = [
        .init(id: 1, name: "Trail Tent", columns: 3, rows: 3, price: 0, level: 1, comfort: 0),
        .init(id: 2, name: "Riverside Cabin", columns: 4, rows: 3, price: 500, level: 5, comfort: 5),
        .init(id: 3, name: "Meadow Cottage", columns: 4, rows: 4, price: 1_500, level: 15, comfort: 12),
        .init(id: 4, name: "Lantern Lodge", columns: 5, rows: 4, price: 4_000, level: 30, comfort: 25),
        .init(id: 5, name: "Hilltop Manor", columns: 6, rows: 4, price: 9_000, level: 40, comfort: 40)
    ]

    static func find(_ id: Int) -> HomeTier { all.first { $0.id == id } ?? all[0] }
}

struct HomePlacement: Codable, Equatable, Identifiable {
    var id = UUID()
    var decorID: String
    var column: Int
    var row: Int
}

struct HomeState: Codable, Equatable {
    var tier = 1
    var placements: [HomePlacement] = []

    var layout: HomeTier { HomeTier.find(tier) }

    func occupant(column: Int, row: Int) -> HomePlacement? {
        placements.first { placement in
            let width = HomeDecor.find(placement.decorID)?.width ?? 1
            return placement.row == row && (placement.column..<placement.column + width).contains(column)
        }
    }

    var comfort: Int {
        layout.comfort + placements.reduce(0) { $0 + (HomeDecor.find($1.decorID)?.comfort ?? 0) }
    }
}

enum HomeError: LocalizedError {
    case locked, funds, level, space, unavailable
    var errorDescription: String? {
        switch self {
        case .locked: "This decoration is still locked."
        case .funds: "You don’t have enough available gold."
        case .level: "Reach the required character level first."
        case .space: "That spot is taken or outside your home."
        case .unavailable: "Every copy of this decoration is already placed."
        }
    }
}

extension Profile {
    var home: HomeState { game.home ?? HomeState() }

    func ownedDecor(_ decor: HomeDecor) -> Int { game.inventory[decor.inventoryID, default: 0] }

    func unplacedDecor(_ decor: HomeDecor) -> Int {
        ownedDecor(decor) - home.placements.filter { $0.decorID == decor.id }.count
    }

    func decorEarned(_ decor: HomeDecor) -> Bool {
        switch decor.unlock {
        case nil: return true
        case .some(.achievement(let id)): return game.unlocked[id] != nil
        case .some(.region(let id)): return worldProgress().regions.contains { $0.id == id && $0.reached }
        case .some(.level(let level)):
            return LevelCurve.level(for: progression.xp, scale: progression.settings.curveScale) >= level
        }
    }

    /// Earned decorations stay owned once found, matching the inventory rule for other keepsakes.
    mutating func reconcileHomeUnlocks() {
        for decor in HomeDecor.catalog where decor.price == nil && game.inventory[decor.inventoryID] == nil && decorEarned(decor) {
            game.inventory[decor.inventoryID] = 1
        }
    }

    mutating func buyDecor(_ id: String, receipt: UUID, now: Date = .now) throws {
        if game.purchases.contains(where: { $0.id == receipt }) { return }
        guard let decor = HomeDecor.find(id), let price = decor.price else { throw HomeError.locked }
        guard decorEarned(decor) else { throw HomeError.locked }
        guard availableGold >= price else { throw HomeError.funds }
        game.purchases.append(Purchase(id: receipt, itemID: decor.inventoryID, price: price, date: now))
        game.inventory[decor.inventoryID, default: 0] += 1
    }

    mutating func upgradeHome(receipt: UUID, now: Date = .now) throws {
        if game.purchases.contains(where: { $0.id == receipt }) { return }
        var state = home
        guard let next = HomeTier.all.first(where: { $0.id == state.tier + 1 }) else { return }
        guard LevelCurve.level(for: progression.xp, scale: progression.settings.curveScale) >= next.level else {
            throw HomeError.level
        }
        guard availableGold >= next.price else { throw HomeError.funds }
        game.purchases.append(Purchase(id: receipt, itemID: next.purchaseID, price: next.price, date: now))
        state.tier = next.id
        game.home = state
    }

    mutating func placeDecor(_ id: String, column: Int, row: Int) throws {
        guard let decor = HomeDecor.find(id) else { throw HomeError.locked }
        guard unplacedDecor(decor) > 0 else { throw HomeError.unavailable }
        var state = home
        let layout = state.layout
        guard row >= 0, row < layout.rows, column >= 0, column + decor.width <= layout.columns,
              (column..<column + decor.width).allSatisfy({ state.occupant(column: $0, row: row) == nil }) else {
            throw HomeError.space
        }
        state.placements.append(HomePlacement(decorID: id, column: column, row: row))
        game.home = state
    }

    mutating func removePlacement(_ id: UUID) {
        var state = home
        state.placements.removeAll { $0.id == id }
        game.home = state
    }
}
