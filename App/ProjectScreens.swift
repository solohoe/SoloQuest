import SwiftUI

struct ProjectScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft: TaskProject?
    @State private var includeArchived = false

    var body: some View {
        let book = model.profile.questBook
        let projects = book.allProjects.filter {
            book.matchesLifeProfile($0.lifeProfileID) && (includeArchived || $0.status != .archived)
        }.sorted { first, second in
            first.pinned == second.pinned ? first.name.localizedStandardCompare(second.name) == .orderedAscending : first.pinned
        }
        List {
            LifeProfileMenu(model: model)
            Toggle("Show archived projects", isOn: $includeArchived)
            if projects.isEmpty { Text("No projects in this view.").foregroundStyle(.secondary) }
            ForEach(projects) { project in
                NavigationLink {
                    ProjectDetail(model: model, id: project.id)
                } label: {
                    LabeledContent {
                        Text(project.status.title).foregroundStyle(.secondary)
                    } label: {
                        Label(project.name, systemImage: project.pinned ? "pin.fill" : "folder")
                    }
                }
            }
        }
        .navigationTitle("Projects")
        .toolbar {
            Button("New project", systemImage: "plus") {
                draft = TaskProject(lifeProfileID: book.activeLifeProfile?.id)
            }
        }
        .sheet(item: $draft) { ProjectEditor(model: model, initial: $0) }
    }
}

private enum ProjectViewChoice: String, CaseIterable, Identifiable {
    case list, checklist, board, milestones
    var id: Self { self }
    var title: String { self == .checklist ? "Tasks" : rawValue.capitalized }
}

struct ProjectDetail: View {
    @ObservedObject var model: ProfileModel
    let id: UUID
    @State private var view = ProjectViewChoice.list
    @State private var chosenView = false
    @State private var editing: TaskProject?
    @State private var creating: Quest?
    @State private var newItem = ""
    @State private var showDone = false
    @State private var editingItem: ProjectListItem?
    @State private var scheduling: ProjectListItem?
    @State private var scheduleDate = Date.now
    @FocusState private var addingItem: Bool

    var body: some View {
        if let project = model.profile.questBook.allProjects.first(where: { $0.id == id }) {
            let tasks = model.profile.questBook.quests.filter { $0.projectID == id }
            VStack(spacing: 0) {
                Picker("Project view", selection: Binding(get: { view }, set: { view = $0; chosenView = true })) {
                    ForEach(ProjectViewChoice.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding()
                switch view {
                case .list: list(project)
                case .checklist: checklist(project, tasks: tasks)
                case .board: board(project, tasks: tasks)
                case .milestones: milestones(project)
                }
            }
            .navigationTitle(project.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Edit") { editing = project }
                Button("New task", systemImage: "plus") {
                    creating = Quest(lifeProfileID: project.lifeProfileID, projectID: project.id)
                    creating?.recurrence = .once
                }
            }
            .sheet(item: $editing) { ProjectEditor(model: model, initial: $0) }
            .sheet(item: $creating) { QuestEditor(model: model, quest: $0) }
            .sheet(item: $editingItem) { ListItemEditor(model: model, projectID: project.id, item: $0) }
            .sheet(item: $scheduling) { item in scheduleSheet(item, project: project) }
            .onAppear {
                // Projects that already use scheduled tasks open on them; list projects open on the list.
                if !chosenView && (project.listItems ?? []).isEmpty && !tasks.isEmpty { view = .checklist }
            }
        }
    }

    /// A simple list of things to do someday, checked off without scheduling or rewards.
    private func list(_ project: TaskProject) -> some View {
        let items = project.listItems ?? []
        let open = items.filter { !$0.done }
        let done = items.filter(\.done).sorted { ($0.completed ?? .distantPast) > ($1.completed ?? .distantPast) }
        return List {
            Section {
                ForEach(open) { item in listRow(item, project: project) }
                    .onMove { source, destination in
                        withAnimation {
                            _ = model.changeQuests { try $0.moveListItems(in: project.id, fromOffsets: source, toOffset: destination) }
                        }
                    }
                HStack {
                    TextField("Add to the list", text: $newItem)
                        .focused($addingItem)
                        .submitLabel(.next)
                        .onSubmit { addItem(project) }
                    Button("Add item", systemImage: "plus.circle.fill") { addItem(project) }
                        .labelStyle(.iconOnly)
                        .disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text(open.isEmpty ? "List" : "\(open.count) to do")
            } footer: {
                Text("A list for this project, like things to print or build next. Items don’t go on your days or earn rewards until you schedule one as a task.")
            }
            if !done.isEmpty {
                Section {
                    Button {
                        withAnimation { showDone.toggle() }
                    } label: {
                        Label(showDone ? "Hide done" : "Show done (\(done.count))", systemImage: showDone ? "chevron.up" : "chevron.down")
                            .font(.subheadline)
                    }
                    if showDone {
                        ForEach(done) { item in listRow(item, project: project) }
                        Button("Clear done items", role: .destructive) {
                            withAnimation { _ = model.changeQuests { try $0.removeListItems(Set(done.map(\.id)), from: project.id) } }
                        }
                    }
                }
            }
        }
    }

    private func listRow(_ item: ProjectListItem, project: TaskProject) -> some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) {
                    _ = model.changeQuests { try $0.setListItem(item.id, done: !item.done, in: project.id) }
                }
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.done ? Color.accentColor : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.done ? "Mark \(item.title) not done" : "Check off \(item.title)")
            Button { editingItem = item } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .strikethrough(item.done)
                        .foregroundStyle(item.done ? Color.secondary : Color.primary)
                    if !item.notes.isEmpty {
                        Text(item.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation { _ = model.changeQuests { try $0.removeListItems([item.id], from: project.id) } }
            }
            if !item.done {
                Button("Schedule", systemImage: "calendar.badge.plus") {
                    scheduleDate = .now
                    scheduling = item
                }
                .tint(.blue)
            }
        }
        .contextMenu {
            if !item.done {
                Button("Schedule as a task", systemImage: "calendar.badge.plus") {
                    scheduleDate = .now
                    scheduling = item
                }
            }
            Button("Edit", systemImage: "pencil") { editingItem = item }
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation { _ = model.changeQuests { try $0.removeListItems([item.id], from: project.id) } }
            }
        }
    }

    private func scheduleSheet(_ item: ProjectListItem, project: TaskProject) -> some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.title).font(.headline)
                    DatePicker("Day", selection: $scheduleDate, in: Date.now..., displayedComponents: .date)
                } footer: {
                    Text("Adds a one-time task to this project on that day and checks the item off the list.")
                }
            }
            .navigationTitle("Schedule as a task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scheduling = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Schedule") {
                        let day = QuestDay(scheduleDate)
                        if model.changeQuests({ _ = try $0.scheduleListItem(item.id, in: project.id, on: day) }) { scheduling = nil }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func addItem(_ project: TaskProject) {
        let text = newItem
        let saved = withAnimation { model.changeQuests { _ = try $0.addListItem(text, to: project.id) } }
        if saved {
            newItem = ""
            addingItem = true
        }
    }

    private func checklist(_ project: TaskProject, tasks: [Quest]) -> some View {
        let today = QuestDay()
        let book = model.profile.questBook
        let progress = model.profile.projectProgress(project, on: today)
        return List {
            Section {
                if !project.details.isEmpty { Text(project.details) }
                LabeledContent("Status", value: project.status.title)
                LabeledContent("Priority", value: project.priority.rawValue.capitalized)
                if let start = project.start.date() {
                    LabeledContent("Starts") { Text(start, format: .dateTime.year().month().day()) }
                }
                if let deadline = project.deadline?.date() {
                    LabeledContent("Deadline") { Text(deadline, format: .dateTime.year().month().day()) }
                }
                if progress.total > 0 {
                    ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                        Text("\(progress.done) of \(progress.total) complete")
                    }
                }
                if progress.plannedMinutes > 0 {
                    LabeledContent("Estimated minutes", value: progress.plannedMinutes.formatted())
                }
                LabeledContent("Linked focus time", value: studyClock(progress.trackedSeconds))
                if let boss = model.profile.game.bosses.first(where: { $0.id == project.bossID }) {
                    LabeledContent("Linked boss", value: boss.name)
                }
                let skills = model.profile.progression.skills.filter { project.skillIDs.contains($0.id) }
                if !skills.isEmpty { LabeledContent("Skills", value: skills.map(\.name).joined(separator: ", ")) }
                if !project.notes.isEmpty { Text(project.notes) }
            }
            NavigationLink("Project calendar and timeline") { CalendarScreen(model: model, projectID: project.id) }
            Section("Tasks") {
                if tasks.isEmpty { Text("Add a task here or assign an existing task to this project.").foregroundStyle(.secondary) }
                ForEach(tasks) { task in
                    NavigationLink {
                        QuestDetail(model: model, id: task.id)
                    } label: {
                        VStack(alignment: .leading) {
                            Label(task.title, systemImage: book.projectTaskComplete(task, on: today)
                                  ? "checkmark.circle.fill" : "circle")
                            if !book.unmetPrerequisites(task, on: today).isEmpty {
                                Text("Waiting for prerequisites").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func board(_ project: TaskProject, tasks: [Quest]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(project.columns) { column in
                    let cards = tasks.filter { task in
                        (task.projectColumnID ?? project.columns.first?.id) == column.id
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(column.name).font(.headline)
                        ForEach(cards) { task in
                            boardCard(task, project: project)
                        }
                        if cards.isEmpty { Text("No tasks").font(.caption).foregroundStyle(.secondary) }
                    }
                    .padding()
                    .frame(width: 235, alignment: .leading)
                    .background(.regularMaterial, in: .rect(cornerRadius: 12))
                    .dropDestination(for: String.self) { values, _ in
                        guard let id = values.first.flatMap(UUID.init(uuidString:)) else { return false }
                        return move(id, project: project, column: column)
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private func boardCard(_ task: Quest, project: TaskProject) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(task.title) { QuestDetail(model: model, id: task.id) }
            Menu("Move to column") {
                ForEach(project.columns) { column in
                    Button(column.name) { _ = move(task.id, project: project, column: column) }
                }
            }
            .font(.caption)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: .rect(cornerRadius: 8))
        .draggable(task.id.uuidString)
    }

    private func move(_ task: UUID, project: TaskProject, column: ProjectColumn) -> Bool {
        model.changeQuests { try $0.moveOnBoard(task, projectID: project.id, columnID: column.id) }
    }

    private func milestones(_ project: TaskProject) -> some View {
        List {
            if project.milestones.isEmpty { Text("Add milestones in Edit project.").foregroundStyle(.secondary) }
            ForEach(project.milestones) { milestone in
                Button {
                    _ = model.changeQuests { book in
                        guard var latest = book.allProjects.first(where: { $0.id == project.id }),
                              let index = latest.milestones.firstIndex(where: { $0.id == milestone.id }) else {
                            throw ProjectError.missing
                        }
                        latest.milestones[index].done.toggle()
                        try book.saveProject(latest)
                    }
                } label: {
                    VStack(alignment: .leading) {
                        Label(milestone.title, systemImage: milestone.done ? "checkmark.circle.fill" : "circle")
                        if let due = milestone.due?.date() {
                            Text(due, format: .dateTime.month().day()).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityValue(milestone.done ? "Complete" : "Open")
            }
        }
    }
}

struct ProjectEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var project: TaskProject
    let captureID: UUID?

    init(model: ProfileModel, initial: TaskProject, captureID: UUID? = nil) {
        self.model = model
        self.captureID = captureID
        _project = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                overview
                organization
                boardColumns
                milestones
            }
            .navigationTitle("Project")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.changeQuests({ book in
                            if let captureID, !book.lifeWorkspace.captures.contains(where: { $0.id == captureID && !$0.note }) {
                                throw LifePlanningError.unavailable
                            }
                            try book.saveProject(project)
                            if let captureID { book.removeCapture(captureID) }
                        }) { dismiss() }
                    }
                }
            }
        }
    }

    private var overview: some View {
        Section("Project") {
            TextField("Name", text: $project.name)
            TextField("Description", text: $project.details, axis: .vertical)
            TextField("Notes", text: $project.notes, axis: .vertical)
            DatePicker("Start", selection: Binding(get: { project.start.date() ?? .now },
                                                  set: { project.start = QuestDay($0) }), displayedComponents: .date)
            optionalDate("Deadline", selection: $project.deadline)
            Picker("Status", selection: $project.status) {
                ForEach(ProjectStatus.allCases) { Text($0.title).tag($0) }
            }
            Picker("Priority", selection: $project.priority) {
                ForEach(ProjectPriority.allCases) { Text($0.rawValue.capitalized).tag($0) }
            }
            TextField("Estimated minutes", value: $project.estimateMinutes, format: .number).keyboardType(.numberPad)
        }
    }

    private var organization: some View {
        Section("Organization") {
            Picker("Life profile", selection: $project.lifeProfileID) {
                Text("Unassigned").tag(UUID?.none)
                ForEach(model.profile.questBook.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
            }
            Toggle("Pin project", isOn: $project.pinned)
            Toggle("Hide project names on system surfaces", isOn: $project.privateOnSystemSurfaces)
            Picker("If unfinished", selection: $project.unfinishedPolicy) {
                Text("Use profile or global setting").tag(UnfinishedPolicy?.none)
                ForEach(UnfinishedPolicy.allCases) { Text($0.title).tag(Optional($0)) }
            }
            Picker("Boss battle", selection: $project.bossID) {
                Text("None").tag(UUID?.none)
                ForEach(model.profile.game.bosses) { Text($0.name).tag(Optional($0.id)) }
            }
            DisclosureGroup("Skills") {
                ForEach(model.profile.progression.skills.filter { !$0.archived }) { skill in
                    Toggle(skill.name, isOn: Binding(get: { project.skillIDs.contains(skill.id) }, set: {
                        if $0 { project.skillIDs.insert(skill.id) } else { project.skillIDs.remove(skill.id) }
                    }))
                }
            }
        }
    }

    private var boardColumns: some View {
        Section("Board columns") {
            ForEach($project.columns) { $column in TextField("Column", text: $column.name) }
                .onDelete { project.columns.remove(atOffsets: $0) }
            Button("Add column") { project.columns.append(ProjectColumn(name: "")) }
        }
    }

    private var milestones: some View {
        Section("Milestones") {
            ForEach($project.milestones) { $item in
                TextField("Milestone", text: $item.title)
                optionalDate("Milestone deadline", selection: $item.due)
            }
            .onDelete { project.milestones.remove(atOffsets: $0) }
            Button("Add milestone") { project.milestones.append(ProjectMilestone()) }
        }
    }

    private func optionalDate(_ title: String, selection: Binding<QuestDay?>) -> some View {
        VStack(alignment: .leading) {
            Toggle(title, isOn: Binding(
                get: { selection.wrappedValue != nil },
                set: { selection.wrappedValue = $0 ? project.start : nil }
            ))
            if selection.wrappedValue != nil {
                DatePicker(title, selection: Binding(
                    get: { selection.wrappedValue?.date() ?? .now },
                    set: { selection.wrappedValue = QuestDay($0) }
                ), displayedComponents: .date)
            }
        }
    }
}

/// Edits a project list item's title and notes.
struct ListItemEditor: View {
    @ObservedObject var model: ProfileModel
    let projectID: UUID
    @State var item: ProjectListItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $item.title)
                TextField("Notes, links or settings", text: $item.notes, axis: .vertical).lineLimit(3...8)
            }
            .navigationTitle("List item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let saved = model.changeQuests {
                            try $0.renameListItem(item.id, title: item.title, notes: item.notes, in: projectID)
                        }
                        if saved { dismiss() }
                    }
                    .disabled(item.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
