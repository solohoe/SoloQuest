import SwiftUI

private enum AppTab: String { case home, quests, skills, study, character }

struct RootView: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingProfile = false
    @State private var capturing = false
    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { home }.tabItem { Label("Home", systemImage: "house") }.tag(AppTab.home)
            NavigationStack {
                QuestScreen(model: model)
            }.tabItem { Label("Quests", systemImage: "checklist") }.tag(AppTab.quests)
            NavigationStack {
                SkillBookScreen(model: model)
            }.tabItem { Label("Skills", systemImage: "book.closed") }.tag(AppTab.skills)
            NavigationStack { StudyScreen(model: model) }.tabItem { Label("Study", systemImage: "timer") }.tag(AppTab.study)
            NavigationStack { CharacterScreen(model: model, editProfile: { editingProfile = true }) }.tabItem { Label("Character", systemImage: "person.crop.circle") }.tag(AppTab.character)
        }
        .onOpenURL { url in
            guard url.scheme == "soloquest", let host = url.host, let tab = AppTab(rawValue: host) else { return }
            selectedTab = tab
            model.reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .soloQuestStudyIntent)) { _ in model.reload() }
        .sheet(isPresented: $editingProfile) {
            ProfileEditor(profile: model.profile, save: model.saveProfile)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            model.reload()
            if !model.profile.onboardingComplete && model.problem == nil { editingProfile = true }
            model.reconcileFocus()
            model.reconcileProgression()
            model.refreshQuestReminders()
            if model.profile.questBook.externalSyncState.settings.anyEnabled {
                await ExternalSyncService.shared.sync(model)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            if scenePhase == .active {
                model.reconcileProgression()
                WidgetRefresh.quests()
                model.refreshQuestReminders()
            }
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
                    LiveCharacterPortrait(profile: model.profile)
                }
                .padding(.vertical, 12)
            }
            Section("Planning") {
                LifeProfileMenu(model: model)
                Button("Quick capture", systemImage: "tray.and.arrow.down") { capturing = true }
                NavigationLink("Inbox") { InboxScreen(model: model) }
                NavigationLink("Search") { WorkspaceSearchScreen(model: model) }
                NavigationLink("Period review") { PeriodicReviewScreen(model: model) }
                NavigationLink("What to work on") { PrioritiesScreen(model: model) }
                NavigationLink("Morning briefing") { MorningBriefing(model: model) }
                NavigationLink("Evening review") { EveningReview(model: model) }
                NavigationLink("Calendar") { CalendarScreen(model: model) }
            }
            TimelineView(.everyMinute) { context in
                TodayQuestSummary(model: model, now: context.date)
            }
            ProgressionSummary(model: model)
            ActiveBossSummary(profile: model.profile)
            RealRewardSummary(model: model)
            NewRecordSummary(model: model)
            WorldSummary(model: model)
            CompanionSummary(model: model)
            SeasonSummary(model: model)
            Section("Small wins") {
                LabeledContent("Recorded", value: model.profile.smallWins.formatted())
                Button("Record a small win", systemImage: "plus.circle") { model.recordWin() }
                Button("Refresh from widgets", systemImage: "arrow.clockwise") { model.reload() }
            }
            Section("Focus") {
                NavigationLink("Open focus timer") { StudyScreen(model: model) }
            }
        }
        .navigationTitle("SoloQuest")
        .sheet(isPresented: $capturing) { CaptureScreen(model: model) }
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
