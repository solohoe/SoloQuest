import SwiftUI

struct RootView: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingProfile = false

    var body: some View {
        TabView {
            NavigationStack { home }.tabItem { Label("Home", systemImage: "house") }
            NavigationStack {
                QuestScreen(model: model)
            }.tabItem { Label("Quests", systemImage: "checklist") }
            NavigationStack {
                SkillBookScreen(model: model)
            }.tabItem { Label("Skills", systemImage: "book.closed") }
            NavigationStack { study }.tabItem { Label("Study", systemImage: "timer") }
            NavigationStack { character }.tabItem { Label("Character", systemImage: "person.crop.circle") }
        }
        .sheet(isPresented: $editingProfile) {
            ProfileEditor(profile: model.profile, save: model.saveProfile)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            model.reload()
            if !model.profile.onboardingComplete && model.problem == nil { editingProfile = true }
            model.reconcileProgression()
            model.refreshQuestReminders()
            await model.reconcileFocus()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            if scenePhase == .active { model.reconcileProgression() }
        }
        .alert("SoloQuest", isPresented: Binding(
            get: { model.problem != nil },
            set: { if !$0 { model.problem = nil } }
        )) {
            Button("OK") { model.problem = nil }
        } message: {
            Text(model.problem ?? "")
        }
    }

    private var home: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(.now, format: .dateTime.weekday(.wide).month(.wide).day())
                        .foregroundStyle(.secondary)
                    Text("Welcome, \(model.profile.displayName)").font(.largeTitle.bold())
                    Text("Level up your real life.").font(.subheadline)
                }
                .padding(.vertical, 12)
            }
            TimelineView(.everyMinute) { context in
                TodayQuestSummary(model: model, now: context.date)
            }
            ProgressionSummary(model: model)
            Section("Small wins") {
                LabeledContent("Recorded", value: model.profile.smallWins.formatted())
                Button("Record a small win", systemImage: "plus.circle") { model.recordWin() }
                Button("Refresh from widgets", systemImage: "arrow.clockwise") { model.reload() }
            }
            Section("Focus") {
                NavigationLink("Open focus timer") { study }
            }
        }
        .navigationTitle("SoloQuest")
    }

    private var study: some View {
        List {
            Section("Focus session") {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let deadline = model.profile.activeFocus(at: context.date) {
                        Text(timerInterval: context.date...deadline, countsDown: true)
                            .font(.largeTitle.monospacedDigit())
                        Button("Stop session", role: .destructive) {
                            Task { await model.stopFocus() }
                        }
                    } else {
                        Text(model.profile.focusEnd == nil ? "25-minute countdown" : "Focus session complete")
                        Button("Start 25-minute focus", systemImage: "play.fill") { model.startFocus() }
                    }
                }
                if let message = model.activityMessage {
                    Text(message).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Study")
    }

    private var character: some View {
        List {
            ProgressionSummary(model: model)
            Section("Profile") {
                Label(model.profile.displayName, systemImage: "person.crop.circle")
                Button("Edit profile") { editingProfile = true }
                NavigationLink("Progression settings") { ProgressionSettingsScreen(model: model) }
            }
        }
        .navigationTitle("Character")
    }

    private func empty(_ title: String, icon: String, detail: String) -> some View {
        ContentUnavailableView(title, systemImage: icon, description: Text(detail))
            .navigationTitle(title)
    }
}

private struct ProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    let profile: Profile
    let save: (String, Bool) -> Void
    @State private var name = ""
    @State private var survival = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Character") {
                    TextField("Character name", text: $name)
                }
                Section {
                    Toggle("Enable character health", isOn: $survival)
                }
            }
            .navigationTitle(profile.onboardingComplete ? "Edit profile" : "Welcome to SoloQuest")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(profile.onboardingComplete ? "Cancel" : "Skip") {
                        if !profile.onboardingComplete { save("", false) }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(name, survival)
                        dismiss()
                    }
                }
            }
            .onAppear {
                name = profile.characterName
                survival = profile.survivalEnabled
            }
        }
        .interactiveDismissDisabled(!profile.onboardingComplete)
    }
}
