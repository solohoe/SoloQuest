import SwiftUI

struct LearningMilestoneEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    let skillID: UUID
    @State private var draft: LearningMilestone
    @State private var resources: String

    init(model: ProfileModel, skillID: UUID, initial: LearningMilestone) {
        self.model = model
        self.skillID = skillID
        _draft = State(initialValue: initial)
        _resources = State(initialValue: initial.resources.joined(separator: "\n"))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Milestone") {
                    TextField("Title", text: $draft.title)
                    Picker("Type", selection: $draft.kind) {
                        ForEach(LearningMilestoneKind.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("Notes or completion criteria", text: $draft.notes, axis: .vertical)
                }
                prerequisites
                work
                Section("Resources") {
                    TextField("One HTTP or HTTPS link per line", text: $resources, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Optional reward") {
                    TextField("XP", value: $draft.reward.xp, format: .number).keyboardType(.numberPad)
                    TextField("Gold", value: $draft.reward.gold, format: .number).keyboardType(.numberPad)
                }
            }
            .navigationTitle("Learning milestone")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }

    private var prerequisites: some View {
        let nodes = model.profile.progression.skills.first { $0.id == skillID }?.learningNodes ?? []
        return Section("Prerequisites") {
            DisclosureGroup("Choose milestones") {
                ForEach(nodes.filter { $0.id != draft.id }) { node in
                    Toggle(node.title, isOn: selection(node.id, in: $draft.prerequisites))
                }
            }
        }
    }

    private var work: some View {
        let book = model.profile.questBook
        return Section("Related work") {
            DisclosureGroup("Tasks and goals") {
                ForEach(book.quests) { quest in
                    Toggle(quest.title, isOn: selection(quest.id, in: $draft.questIDs))
                }
            }
            DisclosureGroup("Projects") {
                ForEach(book.allProjects) { project in
                    Toggle(project.name, isOn: selection(project.id, in: $draft.projectIDs))
                }
            }
        }
    }

    private func selection(_ id: UUID, in ids: Binding<Set<UUID>>) -> Binding<Bool> {
        Binding(get: { ids.wrappedValue.contains(id) }, set: { chosen in
            if chosen { ids.wrappedValue.insert(id) } else { ids.wrappedValue.remove(id) }
        })
    }

    private func save() {
        var value = draft
        value.resources = resources.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if model.changeProgression({ try $0.saveLearningMilestone(value, skillID: skillID) }) { dismiss() }
    }
}
