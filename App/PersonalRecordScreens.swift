import Charts
import SwiftUI

struct PersonalRecordsScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var highlighted: Set<PersonalRecordKind> = []

    var body: some View {
        let records = model.profile.personalRecords()
        let found = Set(records.map(\.kind))
        List {
            Section {
                Text("Records come from your history. Reopening a task or correcting a session updates them.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if records.isEmpty {
                Section {
                    Text("Complete tasks and timed focus sessions to set your first records.").foregroundStyle(.secondary)
                }
            } else {
                Section("Your bests") {
                    ForEach(records) { record in
                        NavigationLink {
                            PersonalRecordDetail(record: record)
                        } label: {
                            PersonalRecordRow(record: record, highlighted: highlighted.contains(record.kind))
                        }
                    }
                }
            }
            let missing = PersonalRecordKind.allCases.filter { !found.contains($0) }
            if !missing.isEmpty {
                Section("Not set yet") {
                    ForEach(missing) { kind in
                        Label(kind.title, systemImage: kind.icon).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Personal records")
        .onAppear {
            let fresh = model.profile.newPersonalRecords()
            guard !fresh.isEmpty else { return }
            highlighted = Set(fresh.map(\.kind))
            model.changeGame { $0.acknowledgePersonalRecords() }
        }
    }
}

private struct PersonalRecordRow: View {
    let record: PersonalRecord
    let highlighted: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: record.kind.icon).font(.title3).foregroundStyle(.tint).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(record.kind.title).font(.headline)
                    if highlighted {
                        Text("New").font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.tint.opacity(0.2), in: .capsule)
                    }
                }
                Text(record.kind.format(record.value)).font(.title3.monospacedDigit())
                if let set = recordDate(record) {
                    Text(set).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private func recordDate(_ record: PersonalRecord) -> String? {
    guard let day = record.day, let date = day.date() else { return nil }
    let text = date.formatted(.dateTime.year().month().day())
    return record.kind.weekly ? "Week of " + text : "Set " + text
}

private struct PersonalRecordDetail: View {
    let record: PersonalRecord

    var body: some View {
        List {
            Section {
                Label(record.kind.title, systemImage: record.kind.icon).font(.headline)
                LabeledContent("Record", value: record.kind.format(record.value))
                if let set = recordDate(record) { Text(set).foregroundStyle(.secondary) }
                if let previous = record.previous {
                    LabeledContent(record.kind.lowerIsBetter ? "Down from" : "Up from", value: record.kind.format(previous))
                }
            }
            if record.improvements.count > 1 {
                Section("Progress") {
                    Chart(record.improvements, id: \.day) { step in
                        if let date = step.day.date() {
                            LineMark(x: .value("Date", date), y: .value("Value", step.value))
                                .interpolationMethod(.stepEnd)
                            PointMark(x: .value("Date", date), y: .value("Value", step.value))
                        }
                    }
                    .frame(height: 180)
                    .accessibilityLabel("Record improvements over time")
                }
            }
            if !record.improvements.isEmpty {
                Section("Improvements") {
                    ForEach(record.improvements.reversed(), id: \.day) { step in
                        LabeledContent {
                            Text(record.kind.format(step.value))
                        } label: {
                            Text(step.day.date()?.formatted(.dateTime.year().month().day()) ?? step.day.widgetKey)
                        }
                    }
                }
            } else if record.kind == .bestStreak {
                Text("Your longest run of perfect days. Days without scheduled tasks don’t break it.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Record")
    }
}

struct NewRecordSummary: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        let fresh = model.profile.newPersonalRecords()
        if !fresh.isEmpty {
            Section("Personal records") {
                NavigationLink {
                    PersonalRecordsScreen(model: model)
                } label: {
                    LabeledContent(fresh.count == 1 ? fresh[0].kind.title : "New personal records",
                                   value: fresh.count == 1 ? fresh[0].kind.format(fresh[0].value) : fresh.count.formatted())
                }
            }
        }
    }
}

struct DayRecordSummary: View {
    @ObservedObject var model: ProfileModel
    let day: QuestDay

    var body: some View {
        let records = model.profile.personalRecords(setOn: day)
        if !records.isEmpty {
            Section("Records set") {
                ForEach(records) { record in
                    LabeledContent(record.kind.title, value: record.kind.format(record.value))
                }
                NavigationLink("All personal records") { PersonalRecordsScreen(model: model) }
            }
        }
    }
}
