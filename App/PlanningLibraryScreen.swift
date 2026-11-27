import SwiftUI

struct PlanningLibraryScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var editing: TaskRoutine?
    @State private var showArchived = false

    var body: some View {
        let book = model.profile.questBook
        let library = book.planningLibrary
        List {
            Section("Routines") {
                if library.routines.isEmpty {
                    Text("Create a routine from saved tasks or a copied schedule.").foregroundStyle(.secondary)
                }
                ForEach(library.routines.filter { (showArchived || !$0.archived) && book.matchesLifeProfile($0.lifeProfileID) }) { routine in
                    NavigationLink {
                        RoutineDetails(model: model, id: routine.id)
                    } label: {
                        LabeledContent(routine.title, value: routine.archived ? "Archived" : "\(routine.entries.count) tasks")
                    }
                }
                Button("New routine", systemImage: "plus") { editing = TaskRoutine(lifeProfileID: book.activeLifeProfile?.id) }
                Toggle("Show archived routines", isOn: $showArchived)
            }
            Section("Task templates") {
                if library.templates.isEmpty {
                    Text("Save a task as a template from its detail screen.").foregroundStyle(.secondary)
                }
                ForEach(library.templates.filter { book.matchesLifeProfile($0.task.lifeProfileID) }) { template in
                    NavigationLink(template.task.title) {
                        TemplateDetails(model: model, template: template)
                    }
                }
            }
            NavigationLink("Copy a day or week") { ScheduleCopyScreen(model: model) }
        }
        .navigationTitle("Routines and templates")
        .sheet(item: $editing) { RoutineEditor(model: model, initial: $0) }
    }
}

private struct TemplateDetails: View {
    @ObservedObject var model: ProfileModel
    let template: TaskTemplate
    @State private var date = Date.now
    @State private var notice: String?

    var body: some View {
        Form {
            if !template.task.details.isEmpty { Text(template.task.details) }
            if !template.task.notes.isEmpty { Text(template.task.notes) }
            ForEach(template.task.subtasks) { Text($0.title) }
            DatePicker("Add on", selection: $date, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
            Button("Add to schedule") {
                if model.changeQuests({ try $0.addTemplate(template.id, on: QuestDay(date)) }) {
                    notice = "Check Upcoming schedule for the selected date."
                }
            }
            if let notice { Text(notice).foregroundStyle(.secondary) }
        }
        .navigationTitle(template.task.title)
    }
}

private struct RoutineDetails: View {
    @ObservedObject var model: ProfileModel
    let id: UUID
    @State private var date = Date.now
    @State private var recurrence: Recurrence = .weekly
    @State private var editing: TaskRoutine?
    @State private var notice: String?

    var body: some View {
        let book = model.profile.questBook
        let library = book.planningLibrary
        if let routine = library.routines.first(where: { $0.id == id }) {
            Form {
                Section("Tasks") {
                    if !routine.notes.isEmpty { Text(routine.notes) }
                    ForEach(routine.entries) { entry in
                        if let template = library.templates.first(where: { $0.id == entry.templateID }) {
                            LabeledContent(template.task.title, value: "Day \(entry.offset + 1)")
                        }
                    }
                }
                if !routine.archived {
                    Section("Schedule") {
                        Button("Add today") { apply(on: QuestDay()) }
                        DatePicker("Start date", selection: $date, in: Calendar.current.startOfDay(for: .now)...,
                                   displayedComponents: .date)
                        Button("Add on selected date") { apply(on: QuestDay(date)) }
                        Picker("Repeat", selection: $recurrence) {
                            ForEach([Recurrence.everyDay, .workdays, .weekly, .biweekly], id: \.self) {
                                Text($0.title).tag($0)
                            }
                        }
                        Button("Schedule repeats") {
                            if model.changeQuests({ try $0.scheduleRoutine(id, on: QuestDay(date), recurrence: recurrence) }) {
                                notice = "Routine repeats scheduled."
                            }
                        }
                        if book.quests.contains(where: { $0.routineID == id && !$0.paused }) {
                            Button("Pause routine repeats") {
                                if model.changeQuests({ try $0.pauseRoutineTasks(id) }) {
                                    notice = "Routine repeats paused."
                                }
                            }
                        }
                    }
                }
                if let notice { Text(notice).foregroundStyle(.secondary) }
                Button("Duplicate routine", systemImage: "plus.square.on.square") {
                    var copy = routine
                    copy.id = UUID()
                    copy.title += " copy"
                    copy.archived = false
                    copy.entries = routine.entries.map { RoutineEntry(templateID: $0.templateID, offset: $0.offset) }
                    editing = copy
                }
                Button(routine.archived ? "Unarchive routine" : "Archive routine") {
                    _ = model.changeQuests { book in
                        var updated = routine
                        updated.archived.toggle()
                        try book.saveRoutine(updated)
                        if updated.archived { try book.pauseRoutineTasks(id) }
                    }
                }
            }
            .navigationTitle(routine.title)
            .toolbar { Button("Edit") { editing = routine } }
            .sheet(item: $editing) { RoutineEditor(model: model, initial: $0) }
        }
    }

    private func apply(on day: QuestDay) {
        if model.changeQuests({ try $0.applyRoutine(id, on: day) }) {
            notice = "Check Upcoming schedule for the selected date."
        }
    }
}

private struct RoutineEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var routine: TaskRoutine

    init(model: ProfileModel, initial: TaskRoutine) {
        self.model = model
        _routine = State(initialValue: initial)
    }

    var body: some View {
        let templates = model.profile.questBook.planningLibrary.templates
        NavigationStack {
            Form {
                TextField("Name", text: $routine.title)
                TextField("Notes", text: $routine.notes, axis: .vertical)
                if !model.profile.questBook.lifeWorkspace.profiles.isEmpty {
                    Picker("Life profile", selection: $routine.lifeProfileID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(model.profile.questBook.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Section("Scheduled tasks") {
                    ForEach($routine.entries) { $entry in
                        if let template = templates.first(where: { $0.id == entry.templateID }) {
                            Stepper("\(template.task.title), day \(entry.offset + 1)", value: $entry.offset, in: 0...6)
                        }
                    }
                    .onDelete { routine.entries.remove(atOffsets: $0) }
                }
                Section("Templates") {
                    ForEach(templates) { template in
                        Button(template.task.title, systemImage: "plus") {
                            routine.entries.append(RoutineEntry(templateID: template.id))
                        }
                    }
                }
            }
            .navigationTitle("Routine")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.changeQuests({ try $0.saveRoutine(routine) }) { dismiss() }
                    }
                    .disabled(routine.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || routine.entries.isEmpty)
                }
            }
        }
    }
}
