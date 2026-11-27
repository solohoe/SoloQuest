import SwiftUI

struct LifeProfileMenu: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let book = model.profile.questBook
        Menu {
            Button {
                _ = model.changeQuests { $0.selectLifeProfile(nil) }
            } label: {
                Label("All profiles", systemImage: book.activeLifeProfile == nil ? "checkmark" : "person.2")
            }
            ForEach(book.lifeWorkspace.profiles) { profile in
                Button {
                    _ = model.changeQuests { $0.selectLifeProfile(profile.id) }
                } label: {
                    Label(profile.name, systemImage: book.activeLifeProfile?.id == profile.id ? "checkmark" : profile.icon)
                }
            }
        } label: {
            Label(book.activeLifeProfile?.name ?? "All profiles", systemImage: book.activeLifeProfile?.icon ?? "person.2")
        }
        .accessibilityLabel("Life profile, \(book.activeLifeProfile?.name ?? "All profiles")")
    }
}

struct LifeProfileScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var editing: LifeProfile?

    var body: some View {
        let book = model.profile.questBook
        List {
            Section("Active view") { LifeProfileMenu(model: model) }
            Section("Profiles") {
                ForEach(book.lifeWorkspace.profiles) { profile in
                    Button { editing = profile } label: {
                        Label(profile.name, systemImage: profile.icon).foregroundStyle(tint(profile.color))
                    }
                }
                Button("New profile", systemImage: "plus") { editing = LifeProfile() }
                Menu("Suggested profiles") {
                    preset("Work", icon: "briefcase", color: "blue")
                    preset("Personal", icon: "person.crop.circle", color: "purple")
                    preset("Fitness", icon: "figure.run", color: "green")
                    preset("Study", icon: "book", color: "orange")
                    preset("Finance", icon: "banknote", color: "green")
                }
            }
        }
        .navigationTitle("Life profiles")
        .sheet(item: $editing) { LifeProfileEditor(model: model, initial: $0) }
    }

    private func preset(_ name: String, icon: String, color: String) -> some View {
        Button(name, systemImage: icon) {
            var value = LifeProfile(name: name, icon: icon, color: color)
            if name == "Work" { value.defaultRecurrence = .weekdays }
            editing = value
        }
    }

    private func tint(_ name: String) -> Color {
        switch name {
        case "green": .green
        case "orange": .orange
        case "purple": .purple
        default: .blue
        }
    }
}

private struct LifeProfileEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var profile: LifeProfile

    init(model: ProfileModel, initial: LifeProfile) {
        self.model = model
        _profile = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Name", text: $profile.name)
                    Picker("Icon", selection: $profile.icon) {
                        ForEach(["person.crop.circle", "briefcase", "figure.run", "book", "banknote", "heart", "house"], id: \.self) {
                            Label($0, systemImage: $0).tag($0)
                        }
                    }
                    Picker("Color", selection: $profile.color) {
                        ForEach(["blue", "green", "orange", "purple"], id: \.self) { Text($0.capitalized).tag($0) }
                    }
                }
                Section("Defaults") {
                    Picker("Recurrence", selection: $profile.defaultRecurrence) {
                        Text("One time").tag(Recurrence.once)
                        Text("Every day").tag(Recurrence.everyDay)
                        Text("Custom workdays").tag(Recurrence.weekdays)
                        Text("Every week").tag(Recurrence.weekly)
                    }
                    Picker("If unfinished", selection: $profile.unfinishedPolicy) {
                        Text("Use global default").tag(UnfinishedPolicy?.none)
                        ForEach(UnfinishedPolicy.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                }
                Section("Work hours") {
                    ForEach(1...7, id: \.self) { day in
                        Toggle(QuestDay.calendar.weekdaySymbols[day - 1], isOn: Binding(
                            get: { profile.workdays.contains(day) },
                            set: { if $0 { profile.workdays.insert(day) } else { profile.workdays.remove(day) } }
                        ))
                    }
                    Toggle("Hide tasks outside work hours", isOn: $profile.hideOutsideHours)
                    if profile.hideOutsideHours {
                        DatePicker("Starts", selection: clock($profile.opensAt), displayedComponents: .hourAndMinute)
                        DatePicker("Ends", selection: clock($profile.closesAt), displayedComponents: .hourAndMinute)
                    }
                }
            }
            .navigationTitle("Life profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.changeQuests({ try $0.saveLifeProfile(profile) }) { dismiss() }
                    }
                }
            }
        }
    }

    private func clock(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding {
            let value = min(1439, minutes.wrappedValue)
            return QuestDay.calendar.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: .now) ?? .now
        } set: {
            let parts = QuestDay.calendar.dateComponents([.hour, .minute], from: $0)
            minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }
}
