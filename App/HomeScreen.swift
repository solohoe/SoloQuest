import SwiftUI

private struct HomeCell: Identifiable, Equatable {
    let column: Int
    let row: Int
    var id: Int { row * 100 + column }
}

struct HomeScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var choosing: HomeCell?
    @State private var selected: HomePlacement?
    @State private var buying: HomeDecor?
    @State private var upgrading = false
    @State private var arranging = false

    var body: some View {
        let profile = model.profile
        let home = profile.home
        let layout = home.layout
        let next = HomeTier.all.first { $0.id == home.tier + 1 }
        List {
            Section {
                LabeledContent(layout.name, value: "Comfort \(home.comfort)")
                HouseView(home: home, appearance: profile.game.appearance, allDone: Self.dayDone(profile))
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                Button(arranging ? "Done arranging" : "Arrange furniture",
                       systemImage: arranging ? "checkmark" : "square.grid.3x3") {
                    withAnimation { arranging.toggle() }
                }
                if arranging {
                    room(home)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    Text("Tap an empty tile to place furniture, or a piece to move or store it. The back wall is at the top.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let next {
                Section("Next home") {
                    LabeledContent(next.name, value: "\(next.columns) × \(next.rows) tiles")
                    LabeledContent("Requirement", value: "Level \(next.level) · \(next.price.formatted()) gold")
                    Button("Upgrade home", systemImage: "hammer") { upgrading = true }
                        .disabled(profile.lifetimeLevel < next.level || profile.availableGold < next.price)
                }
            }
            Section("Furniture") {
                LabeledContent("Available gold", value: profile.availableGold.formatted())
                ForEach(HomeDecor.catalog) { decor in
                    decorRow(decor, profile: profile)
                }
            }
            Section {
                Text("Furniture is cosmetic. Earned pieces stay in your collection, and nothing here expires.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Home")
        .sheet(item: $choosing) { cell in DecorPicker(model: model, cell: cell) }
        .confirmationDialog(selected.flatMap { HomeDecor.find($0.decorID)?.name } ?? "Decoration",
                            isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                            titleVisibility: .visible, presenting: selected) { placement in
            Button("Store in chest") { model.changeGame { $0.removePlacement(placement.id) } }
            Button("Move") {
                model.changeGame { $0.removePlacement(placement.id) }
                choosing = HomeCell(column: placement.column, row: placement.row)
            }
        }
        .confirmationDialog("Buy \(buying?.name ?? "decoration")?", isPresented: Binding(
            get: { buying != nil }, set: { if !$0 { buying = nil } }
        ), titleVisibility: .visible, presenting: buying) { decor in
            Button("Buy for \(decor.price ?? 0) gold") {
                let receipt = UUID()
                model.changeGame { try $0.buyDecor(decor.id, receipt: receipt) }
            }
        }
        .confirmationDialog("Upgrade to \(next?.name ?? "the next home")?", isPresented: $upgrading,
                            titleVisibility: .visible) {
            Button("Upgrade for \(next?.price ?? 0) gold") {
                let receipt = UUID()
                model.changeGame { try $0.upgradeHome(receipt: receipt) }
            }
        } message: {
            Text("Your furniture moves in with you, and the room gains new tiles.")
        }
    }

    /// True when today has tasks and every one is done, so the character celebrates at home.
    static func dayDone(_ profile: Profile) -> Bool {
        let today = WidgetQuestData(profile: profile, at: .now)
        return !today.quests.isEmpty && today.open.isEmpty
    }

    private func room(_ home: HomeState) -> some View {
        let layout = home.layout
        return Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<layout.rows, id: \.self) { row in
                GridRow {
                    ForEach(0..<layout.columns, id: \.self) { column in
                        tile(home, column: column, row: row)
                    }
                }
            }
        }
        .padding(8)
        .background(pigment(home.tier >= 3 ? "honey" : "brown").opacity(0.25), in: .rect(cornerRadius: 12))
    }

    @ViewBuilder
    private func tile(_ home: HomeState, column: Int, row: Int) -> some View {
        if let placement = home.occupant(column: column, row: row), let decor = HomeDecor.find(placement.decorID) {
            if placement.column == column {
                Button { selected = placement } label: {
                    Image(systemName: decor.icon)
                        .font(.title3)
                        .foregroundStyle(pigment(decor.color))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(pigment(decor.color).opacity(0.18), in: .rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .gridCellColumns(decor.width)
                .accessibilityLabel(decor.name)
            }
        } else {
            Button { choosing = HomeCell(column: column, row: row) } label: {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4]))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Empty tile, row \(row + 1), column \(column + 1)")
        }
    }

    private func decorRow(_ decor: HomeDecor, profile: Profile) -> some View {
        let owned = profile.ownedDecor(decor)
        let earned = profile.decorEarned(decor)
        return HStack(spacing: 12) {
            Image(systemName: decor.icon).foregroundStyle(pigment(decor.color)).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(decor.name).font(.headline)
                Text(decorStatus(decor, owned: owned, earned: earned, placed: owned - profile.unplacedDecor(decor)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let price = decor.price, earned {
                Button("\(price) gold") { buying = decor }
                    .buttonStyle(.bordered)
                    .disabled(profile.availableGold < price)
            }
        }
    }

    private func decorStatus(_ decor: HomeDecor, owned: Int, earned: Bool, placed: Int) -> String {
        let size = decor.width == 2 ? "2 tiles" : "1 tile"
        if owned > 0 { return "Owned \(owned) · placed \(placed) · comfort \(decor.comfort) · \(size)" }
        switch decor.unlock {
        case .some(.achievement(let id)) where !earned:
            return "Unlock the " + (AchievementRule.builtIn.first { $0.id == id }?.name ?? "matching") + " achievement"
        case .some(.region(let id)) where !earned:
            return "Reach " + (WorldRegion.catalog.first { $0.id == id }?.name ?? "a new region")
        case .some(.level(let level)) where !earned:
            return "Reach character level \(level)"
        default:
            return "Comfort \(decor.comfort) · \(size)"
        }
    }
}

private struct DecorPicker: View {
    @ObservedObject var model: ProfileModel
    let cell: HomeCell
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let profile = model.profile
        let available = HomeDecor.catalog.filter { profile.unplacedDecor($0) > 0 }
        NavigationStack {
            List {
                if available.isEmpty {
                    Text("Every decoration you own is placed. Buy or earn more below the room.")
                        .foregroundStyle(.secondary)
                }
                ForEach(available) { decor in
                    Button {
                        if model.changeGame({ try $0.placeDecor(decor.id, column: cell.column, row: cell.row) }) { dismiss() }
                    } label: {
                        LabeledContent {
                            Text("\(profile.unplacedDecor(decor)) in chest")
                        } label: {
                            Label(decor.name, systemImage: decor.icon)
                            Text(decor.width == 2 ? "Needs this tile and the one to its right" : "1 tile")
                        }
                    }
                }
            }
            .navigationTitle("Place decoration")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
