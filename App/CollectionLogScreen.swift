import SwiftUI

struct CollectionLogScreen: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let entries = model.profile.collectionEntries()
        let found = entries.filter { $0.found != nil }.count
        let grouped = Dictionary(grouping: entries, by: \.category)
        List {
            Section {
                ProgressView(value: Double(found), total: Double(max(1, entries.count))) {
                    Text("\(found) of \(entries.count) collected")
                }
                Text("Everything you find stays in your log, even if the progress behind it changes later.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Completion rewards") {
                ForEach(Array(CollectionMilestones.percents.enumerated()), id: \.element) { index, percent in
                    let needed = (entries.count * percent + 99) / 100
                    let reward = CollectionMilestones.rewards[index]
                    LabeledContent {
                        Text(found >= needed ? "Earned" : "\(needed - found) to go")
                    } label: {
                        Label("\(percent)% collected", systemImage: found >= needed ? "checkmark.seal.fill" : "seal")
                        Text("\(reward.xp) XP · \(reward.gold) gold")
                    }
                }
            }
            Section("Categories") {
                ForEach(CollectionCategory.allCases) { category in
                    let items = grouped[category] ?? []
                    NavigationLink {
                        CollectionCategoryScreen(model: model, category: category)
                    } label: {
                        LabeledContent {
                            Text("\(items.filter { $0.found != nil }.count) / \(items.count)")
                        } label: {
                            Label(category.title, systemImage: category.icon)
                        }
                    }
                }
            }
            let recent = entries.filter { $0.found != nil }.sorted { ($0.found ?? .distantPast) > ($1.found ?? .distantPast) }.prefix(5)
            if !recent.isEmpty {
                Section("Recently found") {
                    ForEach(Array(recent)) { entry in entryRow(entry) }
                }
            }
        }
        .navigationTitle("Collection log")
    }
}

private struct CollectionCategoryScreen: View {
    @ObservedObject var model: ProfileModel
    let category: CollectionCategory

    var body: some View {
        let entries = model.profile.collectionEntries().filter { $0.category == category }
        List {
            let found = entries.filter { $0.found != nil }
            let missing = entries.filter { $0.found == nil }
            if !found.isEmpty {
                Section("Found") { ForEach(found) { entryRow($0) } }
            }
            if !missing.isEmpty {
                Section("Not found yet") { ForEach(missing) { entryRow($0) } }
            }
        }
        .navigationTitle(category.title)
    }
}

private func entryRow(_ entry: CollectionEntry) -> some View {
    let secret = entry.hidden && entry.found == nil
    return HStack(spacing: 12) {
        Image(systemName: secret ? "questionmark" : entry.icon)
            .foregroundStyle(entry.found == nil ? Color.secondary : Color.accentColor)
            .frame(width: 28)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            Text(secret ? "Hidden achievement" : entry.name)
                .font(.headline)
                .foregroundStyle(entry.found == nil ? Color.secondary : Color.primary)
            if let date = entry.found {
                Text("Found " + date.formatted(.dateTime.year().month().day())).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(secret ? "Keep adventuring to reveal it" : entry.hint).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    .accessibilityElement(children: .combine)
}

struct CollectionSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let entries = model.profile.collectionEntries()
        NavigationLink {
            CollectionLogScreen(model: model)
        } label: {
            LabeledContent("Collection log", value: "\(entries.filter { $0.found != nil }.count) / \(entries.count)")
        }
    }
}
