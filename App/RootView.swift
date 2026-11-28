import SwiftUI

enum AppTab: String { case home, tasks, study, skills, character }

struct RootView: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("rewards.toasts") private var rewardToasts = true
    @State private var editingProfile = false
    @State private var showingSettings = false
    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                TodayScreen(model: model, openTab: { selectedTab = $0 }, openSettings: { showingSettings = true })
            }.tabItem { Label("Home", systemImage: "house") }.tag(AppTab.home)
            NavigationStack { QuestScreen(model: model) }
                .tabItem { Label("Tasks", systemImage: "checklist") }.tag(AppTab.tasks)
            NavigationStack { StudyScreen(model: model) }
                .tabItem { Label("Study", systemImage: "timer") }.tag(AppTab.study)
            NavigationStack { SkillBookScreen(model: model) }
                .tabItem { Label("Skills", systemImage: "book.closed") }.tag(AppTab.skills)
            NavigationStack { CharacterScreen(model: model) }
                .tabItem { Label("Character", systemImage: "person.crop.circle") }.tag(AppTab.character)
        }
        .overlay(alignment: .top) { toast }
        .animation(reduceMotion ? nil : .snappy, value: model.rewardToast)
        .onOpenURL { url in
            guard url.scheme == "soloquest", let host = url.host else { return }
            guard let tab = host == "quests" ? .tasks : AppTab(rawValue: host) else { return }
            selectedTab = tab
            model.reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .soloQuestStudyIntent)) { _ in model.reload() }
        .sheet(isPresented: $editingProfile) {
            ProfileEditor(profile: model.profile, save: model.saveProfile)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsScreen(model: model, editProfile: {
                showingSettings = false
                editingProfile = true
            })
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            model.reload()
            if !model.profile.onboardingComplete && model.problem == nil { editingProfile = true }
            model.reconcileFocus()
            model.reconcileProgression()
            model.refreshQuestReminders()
            AutoBackupService.runIfDue(model)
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

    /// A small pill at the top of the screen that never blocks controls and clears itself.
    @ViewBuilder
    private var toast: some View {
        if rewardToasts, let reward = model.rewardToast {
            Text(rewardText(reward))
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.regularMaterial, in: .capsule)
                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.2)))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                .padding(.top, 4)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
                .accessibilityAddTraits(.isStaticText)
                .task(id: reward.id) {
                    try? await Task.sleep(for: .seconds(1.8))
                    if model.rewardToast?.id == reward.id {
                        withAnimation { model.rewardToast = nil }
                    }
                }
        }
    }

    private func rewardText(_ reward: RewardToast) -> String {
        var parts: [String] = []
        if reward.xp > 0 { parts.append("+\(reward.xp.formatted()) XP") }
        if reward.gold > 0 { parts.append("+\(reward.gold.formatted()) gold") }
        return parts.joined(separator: " · ")
    }
}

struct ProfileEditor: View {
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
