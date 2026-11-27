import SwiftUI

struct WorkspaceSearchScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var query = WorkspaceQuery()
    @State private var name = ""
    @State private var saving = false
    @State private var prepared = false
    @State private var deleting: SearchPreset?

    var body: some View {
        let book = model.profile.questBook
        let matches = model.profile.find(query)
        List {
            filters(book)
            if let presets = book.searchPresets, !presets.isEmpty {
                Section("Saved filters") {
                    ForEach(presets) { preset in
                        Button(preset.title, systemImage: "line.3.horizontal.decrease.circle") { query = preset.query }
                            .swipeActions(allowsFullSwipe: false) {
                                Button(role: .destructive) { deleting = preset } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                }
            }
            if matches.count == 0 {
                Text("No matching items.").foregroundStyle(.secondary)
            } else {
                results(matches)
            }
        }
        .searchable(text: $query.text, prompt: "Name, notes or category")
        .navigationTitle("Search")
        .toolbar { Button("Save filter") { name = ""; saving = true } }
        .onAppear {
            if !prepared {
                query.lifeProfileID = book.activeLifeProfile?.id
                prepared = true
            }
        }
        .onChange(of: query.kind) { _, kind in
            if kind != .all && kind != .tasks {
                query.status = .any
                query.category = ""
            }
        }
        .alert("Save filter", isPresented: $saving) {
            TextField("Filter name", text: $name)
            Button("Save") {
                _ = model.changeQuests { _ = $0.saveSearch(title: name, query: query) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete saved filter?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { preset in
            Button("Delete", role: .destructive) {
                _ = model.changeQuests { $0.removeSearch(preset.id) }
            }
        }
    }

    private func filters(_ book: QuestBook) -> some View {
        Section("Filters") {
            Picker("Item type", selection: $query.kind) {
                ForEach(SearchKind.allCases) { Text($0.rawValue.capitalized).tag($0) }
            }
            Picker("Life profile", selection: $query.lifeProfileID) {
                Text("All profiles").tag(UUID?.none)
                ForEach(book.lifeWorkspace.profiles) { Text($0.name).tag(Optional($0.id)) }
            }
            if query.kind == .all || query.kind == .tasks {
                Picker("Task status", selection: $query.status) {
                    ForEach(SearchTaskStatus.allCases) { Text($0.title).tag($0) }
                }
                TextField("Task category", text: $query.category)
            }
        }
    }

    @ViewBuilder
    private func results(_ matches: WorkspaceMatches) -> some View {
        if !matches.tasks.isEmpty {
            Section("Tasks and goals") {
                ForEach(matches.tasks) { item in
                    NavigationLink(item.title) { QuestDetail(model: model, id: item.id) }
                }
            }
        }
        if !matches.projects.isEmpty {
            Section("Projects") {
                ForEach(matches.projects) { item in
                    NavigationLink(item.name) { ProjectDetail(model: model, id: item.id) }
                }
            }
        }
        if !matches.routines.isEmpty {
            Section("Routines") {
                ForEach(matches.routines) { item in
                    NavigationLink(item.title) { RoutineDetails(model: model, id: item.id) }
                }
            }
        }
        if !matches.captures.isEmpty {
            Section("Inbox and notes") {
                ForEach(matches.captures) { item in
                    NavigationLink(item.text) {
                        if item.note {
                            ScrollView { Text(item.text).textSelection(.enabled).padding() }.navigationTitle("Note")
                        } else {
                            CaptureDetail(model: model, item: item)
                        }
                    }
                }
            }
        }
        if !matches.skills.isEmpty {
            Section("Skills") {
                ForEach(matches.skills) { item in
                    NavigationLink(item.name) {
                        List {
                            XPProgress(xp: model.profile.progression.xp(for: item.id),
                                       scale: model.profile.progression.settings.curveScale)
                        }
                        .navigationTitle(item.name)
                    }
                }
            }
        }
    }
}
