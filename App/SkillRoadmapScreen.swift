import SwiftUI

struct SkillRoadmapScreen: View {
    @ObservedObject var model: ProfileModel
    let skillID: UUID
    @State private var draft: LearningMilestone?

    var body: some View {
        let skill = model.profile.progression.skills.first { $0.id == skillID }
        let rows = skill?.roadmapRows ?? []
        let names = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0.node.title) })
        let completed = Set(rows.filter { $0.node.confirmedAt != nil }.map(\.id))
        List {
            Section {
                let count = rows.count
                if count > 0 {
                    ProgressView(value: Double(completed.count), total: Double(count)) {
                        Text("\(completed.count) of \(count) confirmed")
                    }
                }
                Text("Confirm milestones when you’ve done the work. Skill XP tracks effort and progress.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Learning roadmap") {
                if rows.isEmpty {
                    Text("Add your first milestone or specialization.").foregroundStyle(.secondary)
                }
                ForEach(rows) { row in
                    NavigationLink {
                        LearningMilestoneDetail(model: model, skillID: skillID, nodeID: row.id)
                    } label: {
                        roadmapRow(row, names: names, completed: completed)
                    }
                }
            }
        }
        .navigationTitle(skill.map { "\($0.name) roadmap" } ?? "Learning roadmap")
        .toolbar {
            Button("New milestone", systemImage: "plus") { draft = LearningMilestone() }
        }
        .sheet(item: $draft) { node in
            LearningMilestoneEditor(model: model, skillID: skillID, initial: node)
        }
    }

    private func roadmapRow(_ row: RoadmapRow, names: [UUID: String], completed: Set<UUID>) -> some View {
        let node = row.node
        let parents = node.prerequisites.compactMap { names[$0] }.sorted()
        let icon = node.confirmedAt != nil ? "checkmark.circle.fill"
            : node.prerequisites.isSubset(of: completed) ? "circle" : "lock"
        return HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 3) {
                Text(node.title).font(.headline)
                Text(node.kind.title).font(.caption).foregroundStyle(.secondary)
                if !parents.isEmpty {
                    Label("After " + parents.joined(separator: ", "), systemImage: "arrow.turn.down.right")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.leading, CGFloat(min(row.depth, 3)) * 14)
        .accessibilityElement(children: .combine)
    }
}

private struct LearningMilestoneDetail: View {
    @ObservedObject var model: ProfileModel
    let skillID: UUID
    let nodeID: UUID
    @State private var editing: LearningMilestone?
    @State private var confirming = false

    var body: some View {
        let state = model.profile
        let nodes = state.progression.skills.first { $0.id == skillID }?.learningNodes ?? []
        if let node = nodes.first(where: { $0.id == nodeID }) {
            let confirmed = Set(nodes.filter { $0.confirmedAt != nil }.map(\.id))
            let unmet = nodes.filter { node.prerequisites.contains($0.id) && !confirmed.contains($0.id) }
            let grantID = "learning-" + skillID.uuidString + "-" + node.id.uuidString
            let reward = state.progression.ledger.first(where: { $0.id == grantID })?.reward ?? node.reward
            List {
                Section {
                    LabeledContent("Type", value: node.kind.title)
                    if !node.notes.isEmpty { Text(node.notes) }
                    if let date = node.confirmedAt {
                        LabeledContent("Confirmed") { Text(date, format: .dateTime.year().month().day()) }
                    }
                    if reward.xp > 0 || reward.gold > 0 {
                        LabeledContent("Reward", value: "\(reward.xp) XP · \(reward.gold) gold")
                    }
                }
                if !node.prerequisites.isEmpty {
                    Section("Prerequisites") {
                        ForEach(nodes.filter { node.prerequisites.contains($0.id) }) { parent in
                            LabeledContent(parent.title, value: parent.confirmedAt == nil ? "Open" : "Confirmed")
                        }
                    }
                }
                links(node, book: state.questBook)
                if !node.resources.isEmpty {
                    Section("Resources") {
                        ForEach(Array(node.resources.enumerated()), id: \.offset) { _, address in
                            if let url = LearningMilestone.resourceURL(address) { Link(address, destination: url) }
                        }
                    }
                }
                Section {
                    Button(node.confirmedAt == nil ? "Confirm completion" : "Reopen milestone") { confirming = true }
                        .disabled(node.confirmedAt == nil && !unmet.isEmpty)
                    if !unmet.isEmpty { Text("First confirm each prerequisite.").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(node.title)
            .toolbar { Button("Edit") { editing = node } }
            .sheet(item: $editing) { draft in
                LearningMilestoneEditor(model: model, skillID: skillID, initial: draft)
            }
            .confirmationDialog(node.confirmedAt == nil ? "Confirm this accomplishment?" : "Reopen this milestone?",
                                isPresented: $confirming, titleVisibility: .visible) {
                Button(node.confirmedAt == nil ? "Confirm" : "Reopen") {
                    model.changeProgression {
                        try $0.confirmLearningMilestone(nodeID, skillID: skillID, completed: node.confirmedAt == nil)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func links(_ node: LearningMilestone, book: QuestBook) -> some View {
        if !node.questIDs.isEmpty || !node.projectIDs.isEmpty {
            Section("Related work") {
                ForEach(book.quests.filter { node.questIDs.contains($0.id) }) { quest in
                    NavigationLink(quest.title) { QuestDetail(model: model, id: quest.id) }
                }
                ForEach(book.allProjects.filter { node.projectIDs.contains($0.id) }) { project in
                    NavigationLink(project.name) { ProjectDetail(model: model, id: project.id) }
                }
            }
        }
    }
}
