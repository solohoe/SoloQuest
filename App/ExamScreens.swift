import SwiftUI

/// Exams and certifications with the study pace needed to be ready on time.
struct ExamsSection: View {
    @ObservedObject var model: ProfileModel
    /// Owned by the screen, which presents the editor. A sheet attached to a list section doesn't reliably open.
    @Binding var editing: StudyExam?

    var body: some View {
        let study = model.profile.study
        let exams = study.examList.filter { !$0.taken }.sorted { $0.date < $1.date }
        Section {
            ForEach(exams) { exam in
                // The whole row is tappable, not just its text and progress bar.
                Button { editing = exam } label: { ExamRow(progress: study.progress(for: exam)).contentShape(.rect) }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Taken", systemImage: "checkmark.seal") {
                            var done = exam
                            done.taken = true
                            model.changeStudy { try $0.saveExam(done) }
                        }
                        .tint(.green)
                    }
            }
            Button("Add exam or certification", systemImage: "graduationcap") {
                let date = QuestDay.calendar.date(byAdding: .day, value: 30, to: .now) ?? .now
                editing = StudyExam(date: QuestDay(date))
            }
        } header: {
            Text("Exams")
        } footer: {
            if !exams.isEmpty { Text("Swipe an exam to mark it as taken.") }
        }
    }
}

struct ExamRow: View {
    let progress: ExamProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(progress.exam.name).font(.headline)
                Spacer()
                Text(progress.daysLeft == 0 ? "Today" : progress.daysLeft == 1 ? "Tomorrow" : "\(progress.daysLeft) days")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(min(progress.studiedMinutes, progress.targetMinutes)),
                         total: Double(max(1, progress.targetMinutes)))
                .tint(tint)
            HStack {
                Text("\(progress.studiedMinutes / 60)h \(progress.studiedMinutes % 60)m of \(progress.targetMinutes / 60)h")
                Spacer()
                Text(progress.pace == .reached ? progress.pace.title : "\(progress.minutesPerDay) min/day · \(progress.pace.title)")
                    .foregroundStyle(tint)
            }
            .font(.caption)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var tint: Color {
        switch progress.pace {
        case .ahead, .reached: .green
        case .onTrack: .accentColor
        case .behind: .orange
        case .past: .secondary
        }
    }
}

struct ExamEditor: View {
    @ObservedObject var model: ProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var exam: StudyExam

    init(model: ProfileModel, exam: StudyExam) {
        self.model = model
        _exam = State(initialValue: exam)
    }

    var body: some View {
        let existing = model.profile.study.examList.contains { $0.id == exam.id }
        NavigationStack {
            Form {
                Section {
                    TextField("Exam or certification", text: $exam.name)
                    DatePicker("Exam date", selection: Binding(get: { exam.date.date() ?? .now }, set: { exam.date = QuestDay($0) }),
                               in: Date.now..., displayedComponents: .date)
                    Stepper("Study goal: \(exam.targetHours) hours", value: $exam.targetHours, in: 1...1_000)
                    Picker("Counts study for", selection: $exam.subjectID) {
                        Text("All subjects").tag(UUID?.none)
                        ForEach(model.profile.study.subjects) { Text($0.name).tag(Optional($0.id)) }
                    }
                } footer: {
                    Text("Study time from today onward counts toward the goal. SoloQuest shows the daily minutes needed and whether you're on track.")
                }
                if existing {
                    Section {
                        Button("Delete exam", role: .destructive) {
                            model.changeStudy { $0.removeExam(exam.id) }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existing ? "Edit exam" : "New exam")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let input = exam
                        if model.changeStudy({ try $0.saveExam(input) }) { dismiss() }
                    }
                    .disabled(exam.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
