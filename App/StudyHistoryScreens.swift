import SwiftUI

struct ManualStudyScreen: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var plan = StudyPlan()
    @State private var minutes = 25
    @State private var ended = Date.now

    var body: some View {
        Form {
            Section("Manual session") {
                TextField("Focused minutes", value: $minutes, format: .number).keyboardType(.numberPad)
                DatePicker("Ended", selection: $ended, in: ...Date.now)
            }
            StudyPlanFields(model: model, plan: $plan)
        }
        .navigationTitle("Log study")
        .toolbar {
            Button("Save") {
                if model.changeStudy({ try $0.log(plan: plan, minutes: minutes, ended: ended) }) { dismiss() }
            }
        }
    }
}

struct StudyHistoryScreen: View {
    @ObservedObject var model: ProfileModel

    var body: some View {
        List {
            let sessions = model.profile.study.sessions.sorted { $0.ended > $1.ended }
            if sessions.isEmpty { Text("Saved sessions will appear here.").foregroundStyle(.secondary) }
            ForEach(sessions) { session in
                NavigationLink {
                    StudySessionEditor(model: model, session: session)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        let subject = model.profile.study.subjects.first { $0.id == session.subjectID }?.name
                        Text(session.taskFocus?.title ?? subject ?? "Study")
                        Text("\(session.mode?.title ?? "Manual") · \(studyClock(session.seconds))")
                            .foregroundStyle(.secondary)
                        Text(session.ended, format: .dateTime.month().day().year().hour().minute()).font(.caption)
                    }
                }
            }
        }
        .navigationTitle("Session history")
    }
}

private struct StudySessionEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    let session: StudySession
    @State private var notes: String
    @State private var minutes: Int
    @State private var confirming = false

    init(model: ProfileModel, session: StudySession) {
        self.model = model
        self.session = session
        _notes = State(initialValue: session.notes)
        _minutes = State(initialValue: session.minutes)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Source", value: session.mode?.title ?? "Manual log")
                if session.manual {
                    TextField("Focused minutes", value: $minutes, format: .number).keyboardType(.numberPad)
                } else {
                    LabeledContent("Focused time", value: studyClock(session.seconds))
                }
                TextField("Notes", text: $notes, axis: .vertical)
            }
            Section {
                Button("Delete session", role: .destructive) { confirming = true }
            }
        }
        .navigationTitle(session.taskFocus == nil ? "Study session" : "Task focus session")
        .toolbar {
            Button("Save") {
                if model.changeStudy({ try $0.correct(session.id, notes: notes, minutes: session.manual ? minutes : nil) }) {
                    dismiss()
                }
            }
        }
        .confirmationDialog("Delete this study session?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete session", role: .destructive) {
                if model.changeStudy({ $0.sessions.removeAll { $0.id == session.id } }) { dismiss() }
            }
        } message: {
            Text("Its study rewards and linked progress will be reversed.")
        }
    }
}

struct StudyGoalsScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var draft: StudySubject?
    @State private var settings = StudySettings()

    var body: some View {
        Form {
            Section("Study targets") {
                TextField("Weekly minutes", value: $settings.weeklyMinutes, format: .number).keyboardType(.numberPad)
                TextField("Monthly minutes", value: $settings.monthlyMinutes, format: .number).keyboardType(.numberPad)
                Text("Use 0 to leave a target unset.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Study rewards") {
                Stepper("\(settings.xpPerMinute) XP per focused minute", value: $settings.xpPerMinute, in: 0...100)
                Stepper("1 gold per \(settings.goldInterval) minutes", value: $settings.goldInterval, in: 1...120)
            }
            Section("Subjects") {
                ForEach(model.profile.study.subjects) { subject in
                    Button(subject.name) { draft = subject }
                }
                Button("Add subject", systemImage: "plus") { draft = StudySubject(name: "") }
            }
        }
        .navigationTitle("Subjects and goals")
        .onAppear { settings = model.profile.study.settings }
        .toolbar {
            Button("Save") {
                model.changeStudy { book in
                    book.settings.weeklyMinutes = max(0, settings.weeklyMinutes)
                    book.settings.monthlyMinutes = max(0, settings.monthlyMinutes)
                    book.settings.xpPerMinute = settings.xpPerMinute
                    book.settings.goldInterval = settings.goldInterval
                }
            }
        }
        .sheet(item: $draft) { subject in
            SubjectEditor(model: model, subject: subject)
        }
    }
}

private struct SubjectEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var subject: StudySubject

    init(model: ProfileModel, subject: StudySubject) {
        self.model = model
        _subject = State(initialValue: subject)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $subject.name)
                TextField("Weekly minutes", value: $subject.weeklyMinutes, format: .number).keyboardType(.numberPad)
                TextField("Monthly minutes", value: $subject.monthlyMinutes, format: .number).keyboardType(.numberPad)
            }
            .navigationTitle("Study subject")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var edited = subject
                        edited.name = edited.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        edited.weeklyMinutes = max(0, edited.weeklyMinutes)
                        edited.monthlyMinutes = max(0, edited.monthlyMinutes)
                        if model.changeStudy({ book in
                            guard !edited.name.isEmpty else { throw StudyError.invalidSubject }
                            if let index = book.subjects.firstIndex(where: { $0.id == edited.id }) {
                                book.subjects[index] = edited
                            } else {
                                book.subjects.append(edited)
                            }
                        }) { dismiss() }
                    }
                }
            }
        }
    }
}
