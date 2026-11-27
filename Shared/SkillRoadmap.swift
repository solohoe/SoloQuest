import Foundation

enum LearningMilestoneKind: String, Codable, CaseIterable, Identifiable {
    case specialization, milestone, certification, exercise
    var id: Self { self }
    var title: String { self == .exercise ? "Practical exercise" : rawValue.capitalized }
}

struct LearningMilestone: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var kind: LearningMilestoneKind = .milestone
    var notes = ""
    var prerequisites: Set<UUID> = []
    var questIDs: Set<UUID> = []
    var projectIDs: Set<UUID> = []
    var resources: [String] = []
    var reward = Reward(xp: 0, gold: 0)
    var confirmedAt: Date?

    static func resourceURL(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}

struct RoadmapRow: Identifiable {
    let node: LearningMilestone
    let depth: Int
    var id: UUID { node.id }
}

enum RoadmapError: LocalizedError {
    case missing, title, link, cycle, unmet, dependents

    var errorDescription: String? {
        switch self {
        case .missing: "This learning milestone is unavailable."
        case .title: "Enter a milestone title."
        case .link: "Use complete HTTP or HTTPS addresses for learning resources."
        case .cycle: "This prerequisite would create a loop."
        case .unmet: "Confirm the prerequisites before completing this milestone."
        case .dependents: "Reopen the dependent milestones before undoing this one."
        }
    }
}

extension Skill {
    var learningNodes: [LearningMilestone] { roadmap ?? [] }

    var roadmapRows: [RoadmapRow] {
        let nodes = learningNodes
        var depth: [UUID: Int] = [:]
        var remaining = nodes
        var rows: [RoadmapRow] = []
        while !remaining.isEmpty {
            let ready = remaining.filter { $0.prerequisites.allSatisfy { depth[$0] != nil } }
            guard !ready.isEmpty else {
                rows.append(contentsOf: remaining.map { RoadmapRow(node: $0, depth: 0) })
                break
            }
            for node in ready {
                let level = (node.prerequisites.compactMap { depth[$0] }.max() ?? -1) + 1
                depth[node.id] = level
                rows.append(RoadmapRow(node: node, depth: level))
            }
            remaining.removeAll { depth[$0.id] != nil }
        }
        return rows
    }
}

extension Progression {
    mutating func saveLearningMilestone(_ input: LearningMilestone, skillID: UUID) throws {
        guard let index = skills.firstIndex(where: { $0.id == skillID }) else { throw RoadmapError.missing }
        var node = input
        node.title = node.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !node.title.isEmpty else { throw RoadmapError.title }
        guard node.resources.allSatisfy({ LearningMilestone.resourceURL($0) != nil }) else { throw RoadmapError.link }
        node.reward.xp = min(100_000, max(0, node.reward.xp))
        node.reward.gold = min(100_000, max(0, node.reward.gold))
        var nodes = skills[index].learningNodes
        let id = node.id
        let keys = Set(nodes.map(\.id))
        guard !node.prerequisites.contains(id), node.prerequisites.isSubset(of: keys) else { throw RoadmapError.cycle }
        if let previous = nodes.firstIndex(where: { $0.id == id }) {
            node.confirmedAt = nodes[previous].confirmedAt
            nodes[previous] = node
        } else {
            node.confirmedAt = nil
            nodes.append(node)
        }
        try Self.validateRoadmap(nodes)
        skills[index].roadmap = nodes
    }

    static func validateRoadmap(_ nodes: [LearningMilestone]) throws {
        let keys = Set(nodes.map(\.id))
        guard keys.count == nodes.count, nodes.allSatisfy({ $0.prerequisites.isSubset(of: keys) }) else {
            throw RoadmapError.cycle
        }
        var pending = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0.prerequisites.count) })
        let edges = nodes.flatMap { node in node.prerequisites.map { ($0, node.id) } }
        let successors = Dictionary(grouping: edges, by: { $0.0 })
        var ready = nodes.filter { $0.prerequisites.isEmpty }.map(\.id)
        var visited = 0
        while let id = ready.popLast() {
            visited += 1
            for (_, next) in successors[id] ?? [] {
                pending[next, default: 0] -= 1
                if pending[next] == 0 { ready.append(next) }
            }
        }
        guard visited == nodes.count else { throw RoadmapError.cycle }
        let confirmed = Set(nodes.filter { $0.confirmedAt != nil }.map(\.id))
        guard nodes.allSatisfy({ $0.confirmedAt == nil || $0.prerequisites.isSubset(of: confirmed) }) else {
            throw RoadmapError.unmet
        }
    }

    mutating func confirmLearningMilestone(_ id: UUID, skillID: UUID, completed: Bool, at date: Date = .now) throws {
        guard let skillIndex = skills.firstIndex(where: { $0.id == skillID }) else { throw RoadmapError.missing }
        var nodes = skills[skillIndex].learningNodes
        guard let index = nodes.firstIndex(where: { $0.id == id }) else { throw RoadmapError.missing }
        if completed {
            let confirmed = Set(nodes.filter { $0.confirmedAt != nil }.map(\.id))
            guard nodes[index].prerequisites.isSubset(of: confirmed) else { throw RoadmapError.unmet }
            if nodes[index].confirmedAt == nil { nodes[index].confirmedAt = date }
        } else {
            guard !nodes.contains(where: { $0.confirmedAt != nil && $0.prerequisites.contains(id) })
            else { throw RoadmapError.dependents }
            nodes[index].confirmedAt = nil
        }
        skills[skillIndex].roadmap = nodes
    }

    mutating func reconcileLearningRewards() {
        for skill in skills {
            for node in skill.learningNodes {
                let id = "learning-" + skill.id.uuidString + "-" + node.id.uuidString
                guard let date = node.confirmedAt,
                      node.reward.xp > 0 || node.reward.gold > 0 || ledger.contains(where: { $0.id == id }) else { continue }
                putGameGrant(id: id, title: node.title,
                             reward: node.reward, day: QuestDay(date), skillXP: [skill.id: node.reward.xp])
            }
        }
    }
}
