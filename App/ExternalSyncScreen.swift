import EventKit
import SwiftUI

struct ExternalSyncScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var calendars: [ExternalCalendar] = []
    @State private var lists: [ExternalCalendar] = []
    @State private var syncing = false
    @State private var confirmingRemoval = false
    private let service = ExternalSyncService.shared

    var body: some View {
        let state = model.profile.questBook.externalSyncState
        let settings = state.settings
        let exported = state.links.filter { $0.kind == .blockEvent }.count
        Form {
            Section {
                Toggle("Add time blocks to Calendar", isOn: binding(\.exportBlocks, needs: .event))
                if settings.exportBlocks {
                    Picker("Calendar", selection: binding(\.exportCalendarID)) {
                        Text("SoloQuest calendar").tag(String?.none)
                        ForEach(calendars.filter(\.writable)) { Text($0.title).tag(Optional($0.id)) }
                    }
                    LabeledContent("Events created", value: exported.formatted())
                }
                if exported > 0 {
                    Button("Remove SoloQuest events from Calendar", role: .destructive) { confirmingRemoval = true }
                }
            } header: {
                Text("Time blocks")
            } footer: {
                Text("SoloQuest owns these events. Edits made in Calendar are replaced at the next sync, and past events are left as they are. Blocks in private projects appear as “Focus block”.")
            }
            Section {
                Toggle("Show Calendar events", isOn: binding(\.importEvents, needs: .event))
                if settings.importEvents {
                    ForEach(calendars) { calendar in
                        Toggle(calendar.title, isOn: Binding(
                            get: { settings.importCalendarIDs.isEmpty || settings.importCalendarIDs.contains(calendar.id) },
                            set: { on in update { chosen in
                                var ids = chosen.importCalendarIDs.isEmpty ? Set(calendars.map(\.id)) : Set(chosen.importCalendarIDs)
                                if on { ids.insert(calendar.id) } else { ids.remove(calendar.id) }
                                chosen.importCalendarIDs = ids.count == calendars.count ? [] : ids.sorted()
                            } }
                        ))
                    }
                }
            } header: {
                Text("Calendar events")
            } footer: {
                Text("Calendar owns these events. SoloQuest shows them read-only in its calendar and never changes them.")
            }
            Section {
                Toggle("Import reminders into the Inbox", isOn: binding(\.importReminders, needs: .reminder))
                if settings.importReminders {
                    Picker("List", selection: binding(\.reminderListID)) {
                        Text("Default list").tag(String?.none)
                        ForEach(lists) { Text($0.title).tag(Optional($0.id)) }
                    }
                    Toggle("Complete reminders handled in SoloQuest", isOn: binding(\.completeHandledReminders))
                }
            } header: {
                Text("Reminders")
            } footer: {
                Text("Reminders owns an item while it waits in your Inbox, so completing or deleting it in Reminders removes it here. When you convert or remove it in SoloQuest, SoloQuest takes ownership and can mark the reminder complete.")
            }
            Section {
                Stepper("Sync the next \(settings.horizonDays) days", value: binding(\.horizonDays), in: 1...60)
                Button(syncing ? "Syncing…" : "Sync now", systemImage: "arrow.triangle.2.circlepath") {
                    Task { await runSync() }
                }
                .disabled(syncing || !settings.anyEnabled)
                if let last = state.lastSync {
                    LabeledContent("Last sync") { Text(last, format: .dateTime.month().day().hour().minute()) }
                }
                ForEach(state.notices, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("Sync runs when SoloQuest opens. Data stays on this iPhone and in your own Calendar and Reminders accounts. Backups leave out imported Calendar events.")
            }
        }
        .navigationTitle("Calendar and Reminders")
        .onAppear(perform: refreshLists)
        .confirmationDialog("Remove SoloQuest events?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Remove events", role: .destructive) {
                service.removeExportedEvents(model)
                update { $0.exportBlocks = false }
            }
        } message: {
            Text("This deletes the events SoloQuest added to Calendar and turns off time block export.")
        }
    }

    private func refreshLists() {
        calendars = service.calendars(.event)
        lists = service.calendars(.reminder)
    }

    private func update(_ change: @escaping (inout ExternalSyncSettings) -> Void) {
        _ = model.changeQuests { $0.updateSyncSettings(change) }
    }

    private func binding<Value>(_ path: WritableKeyPath<ExternalSyncSettings, Value>) -> Binding<Value> {
        Binding(get: { model.profile.questBook.externalSyncState.settings[keyPath: path] },
                set: { value in update { $0[keyPath: path] = value } })
    }

    /// Turning a feature on asks iOS for access first, and stays off if access is declined.
    private func binding(_ path: WritableKeyPath<ExternalSyncSettings, Bool>, needs type: EKEntityType) -> Binding<Bool> {
        Binding(get: { model.profile.questBook.externalSyncState.settings[keyPath: path] },
                set: { on in
                    guard on else { return update { $0[keyPath: path] = false } }
                    Task {
                        let granted = service.access(type) == .granted ? true : await service.requestAccess(type)
                        guard granted else {
                            model.problem = type == .event
                                ? "Allow full Calendar access for SoloQuest in Settings to use this."
                                : "Allow full Reminders access for SoloQuest in Settings to use this."
                            return
                        }
                        update { $0[keyPath: path] = true }
                        refreshLists()
                        await runSync()
                    }
                })
    }

    private func runSync() async {
        syncing = true
        await service.sync(model)
        syncing = false
    }
}
