import SwiftUI

extension Skill {
    /// The skill's color, matching the Skills tab.
    var tint: Color {
        switch color {
        case "green": Color(red: 0.26, green: 0.57, blue: 0.32)
        case "blue": .blue
        case "orange": .orange
        case "purple": .purple
        default: .secondary
        }
    }
}

extension Quest {
    /// The skills this task trains, highest share first.
    func trainedSkills(in progression: Progression) -> [(skill: Skill, share: Int)] {
        let weights = skillWeights ?? [:]
        return progression.skills.compactMap { skill in
            guard let share = weights[skill.id], share > 0 else { return nil }
            return (skill, share)
        }
        .sorted { $0.share != $1.share ? $0.share > $1.share : $0.skill.name < $1.skill.name }
    }
}

/// A compact colored tag with the main skill a task trains, plus a count of any others.
struct SkillTag: View {
    let skills: [(skill: Skill, share: Int)]

    var body: some View {
        if let main = skills.first {
            HStack(spacing: 3) {
                Image(systemName: main.skill.icon).imageScale(.small)
                Text(main.skill.name)
                if skills.count > 1 { Text("+\(skills.count - 1)") }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(main.skill.tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(main.skill.tint.opacity(0.14), in: .capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Skill: " + skills.map { "\($0.skill.name) \($0.share)%" }.joined(separator: ", "))
        }
    }
}

/// A list row naming every skill a task trains with its share.
struct SkillShareRow: View {
    let skills: [(skill: Skill, share: Int)]

    var body: some View {
        LabeledContent("Skill") {
            if skills.isEmpty {
                Text("None")
            } else {
                VStack(alignment: .trailing, spacing: 2) {
                    ForEach(skills, id: \.skill.id) { item in
                        Label(skills.count == 1 ? item.skill.name : "\(item.skill.name) \(item.share)%", systemImage: item.skill.icon)
                            .foregroundStyle(item.skill.tint)
                    }
                }
            }
        }
    }
}
