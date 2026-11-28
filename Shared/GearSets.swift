import Foundation

/// Original equipment lines for melee, ranged and magic, from beginner gear to late-game sets.
/// Each tier is bought with gold once its lifetime level is reached.
enum GearSets {
    struct Tier {
        let id: String
        let name: String
        let color: String
        let level: Int
        let rarity: GearRarity
        let priceScale: Int
    }

    struct Piece {
        let id: String
        let name: String
        let slot: GearSlot
        let style: String
        let price: Int
    }

    struct Line {
        let family: String
        let tiers: [Tier]
        let pieces: [Piece]
    }

    static let lines: [Line] = [
        Line(family: "Melee", tiers: [
            Tier(id: "copper", name: "Copper", color: "copper", level: 1, rarity: .common, priceScale: 1),
            Tier(id: "iron", name: "Iron", color: "iron", level: 10, rarity: .uncommon, priceScale: 3),
            Tier(id: "steel", name: "Steel", color: "steel", level: 20, rarity: .rare, priceScale: 7),
            Tier(id: "moonsilver", name: "Moonsilver", color: "moonsilver", level: 35, rarity: .epic, priceScale: 15),
            Tier(id: "emberforged", name: "Emberforged", color: "ember", level: 50, rarity: .legendary, priceScale: 30),
            Tier(id: "starmetal", name: "Starmetal", color: "starmetal", level: 70, rarity: .mythic, priceScale: 60)
        ], pieces: [
            Piece(id: "sword", name: "Sword", slot: .weapon, style: "sword", price: 40),
            Piece(id: "helm", name: "Full Helm", slot: .helmet, style: "fullHelm", price: 35),
            Piece(id: "platebody", name: "Breastplate", slot: .chest, style: "platebody", price: 80),
            Piece(id: "platelegs", name: "Greaves", slot: .legs, style: "platelegs", price: 60),
            Piece(id: "kiteshield", name: "Kite Shield", slot: .shield, style: "kiteShield", price: 50)
        ]),
        Line(family: "Ranged", tiers: [
            Tier(id: "leather", name: "Leather", color: "leather", level: 1, rarity: .common, priceScale: 1),
            Tier(id: "hardleather", name: "Hardleather", color: "hardleather", level: 15, rarity: .rare, priceScale: 5),
            Tier(id: "wyrmhide", name: "Wyrmhide", color: "wyrmhide", level: 40, rarity: .legendary, priceScale: 20)
        ], pieces: [
            Piece(id: "coif", name: "Coif", slot: .helmet, style: "coif", price: 25),
            Piece(id: "jerkin", name: "Jerkin", slot: .chest, style: "leatherBody", price: 60),
            Piece(id: "chaps", name: "Chaps", slot: .legs, style: "chaps", price: 45),
            Piece(id: "vambraces", name: "Vambraces", slot: .gloves, style: "vambraces", price: 30),
            Piece(id: "bow", name: "Bow", slot: .weapon, style: "bow", price: 50)
        ]),
        Line(family: "Magic", tiers: [
            Tier(id: "apprentice", name: "Apprentice", color: "apprentice", level: 1, rarity: .common, priceScale: 1),
            Tier(id: "adept", name: "Adept", color: "adept", level: 25, rarity: .epic, priceScale: 8),
            Tier(id: "arcanist", name: "Arcanist", color: "arcanist", level: 55, rarity: .legendary, priceScale: 25)
        ], pieces: [
            Piece(id: "hat", name: "Hat", slot: .helmet, style: "wizardHat", price: 30),
            Piece(id: "robetop", name: "Robe Top", slot: .chest, style: "robeTop", price: 60),
            Piece(id: "robeskirt", name: "Robe Skirt", slot: .legs, style: "robeBottom", price: 45),
            Piece(id: "staff", name: "Staff", slot: .weapon, style: "staff", price: 55)
        ])
    ]

    static let generated: [Gear] = lines.flatMap { line in
        line.tiers.flatMap { tier in
            line.pieces.map { piece in
                Gear(id: tier.id + "-" + piece.id, name: tier.name + " " + piece.name, slot: piece.slot,
                     rarity: tier.rarity, color: tier.color,
                     description: "\(line.family) equipment. Available from level \(tier.level).",
                     price: piece.price * tier.priceScale, unlock: nil, minimumLevel: tier.level, style: piece.style)
            }
        }
    }

    static func family(of item: Gear) -> String {
        lines.first { line in line.tiers.contains { item.id.hasPrefix($0.id + "-") } }?.family ?? "Other"
    }
}

extension Profile {
    /// Buys shop gear once its level requirement is met. Purchases stay idempotent by receipt ID.
    mutating func buyGear(_ item: Gear, id: UUID, now: Date = .now) throws {
        guard (item.minimumLevel ?? 0) <= lifetimeLevel else { throw GameError.locked }
        try game.buy(item, available: availableGold, id: id, now: now)
    }
}
