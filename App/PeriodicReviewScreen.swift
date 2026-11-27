import Charts
import SwiftUI
import UniformTypeIdentifiers

struct PeriodicReviewScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var period: ReviewPeriod = .weekly
    @State private var reference = Date.now
    @State private var export: ReviewCSV?
    @State private var exporting = false
    @State private var notice: String?

    var body: some View {
        let profile = model.profile
        let scope = profile.questBook.activeLifeProfile?.id
        let review = profile.periodReview(period, containing: reference, scope: scope)
        List {
            Section {
                LifeProfileMenu(model: model)
                Picker("Period", selection: $period) {
                    ForEach(ReviewPeriod.allCases) { Text($0.rawValue.capitalized).tag($0) }
                }
                DatePicker("Date in period", selection: $reference, in: ...Date.now, displayedComponents: .date)
            }
            if let review {
                comparison(review)
                Section("Completion trend") { trend(review) }
                breakdown("Focus time by profile", entries: review.current.byProfile)
                breakdown("Focus time by project", entries: review.current.byProject)
                breakdown("Focus time by skill", entries: review.current.bySkill)
                deadlines(review)
                if !review.suggestions.isEmpty {
                    Section("Next steps") { ForEach(review.suggestions, id: \.self) { Text($0) } }
                }
                Button("Export CSV", systemImage: "square.and.arrow.up") {
                    export = ReviewCSV(data: Data(review.csv().utf8))
                    exporting = true
                }
            }
            if let notice { Text(notice).foregroundStyle(.secondary) }
        }
        .navigationTitle("Period review")
        .fileExporter(isPresented: $exporting, document: export, contentType: .commaSeparatedText,
                      defaultFilename: "SoloQuest-\(period.rawValue)-review") { result in
            switch result {
            case .success: notice = "Review exported."
            case .failure: notice = "The review could not be saved."
            }
        }
    }

    private func comparison(_ review: PeriodReview) -> some View {
        let a = review.current
        let b = review.previous
        return Section("Selected period and previous period") {
            Text("\(range(a)) · Previously \(range(b))")
                .font(.caption).foregroundStyle(.secondary)
            compare("Daily tasks done", current: a.completed.formatted(), prior: b.completed.formatted())
            compare("Completion rate", current: percent(a.completion), prior: percent(b.completion))
            compare("Long-term goals done", current: a.goalCompletions.formatted(), prior: b.goalCompletions.formatted())
            compare("Focus time", current: studyClock(a.focusSeconds), prior: studyClock(b.focusSeconds))
            compare("Study time", current: studyClock(a.studySeconds), prior: studyClock(b.studySeconds))
            compare("XP earned", current: a.xp.formatted(), prior: b.xp.formatted())
            compare("Gold earned", current: a.gold.formatted(), prior: b.gold.formatted())
            compare("Skill levels gained", current: a.skillLevels.formatted(), prior: b.skillLevels.formatted())
            if let best = a.days.filter({ $0.completed > 0 }).max(by: { $0.completed < $1.completed }),
               let date = best.day.date() {
                LabeledContent("Most tasks in one day") {
                    Text("\(best.completed) · \(date.formatted(.dateTime.month().day()))")
                }
            }
        }
    }

    private func compare(_ title: String, current: String, prior: String) -> some View {
        LabeledContent(title) {
            VStack(alignment: .trailing, spacing: 3) {
                Text(current)
                Text("Previously \(prior)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "No tasks"
    }

    private func range(_ metrics: PeriodMetrics) -> String {
        let start = metrics.start.date()?.formatted(.dateTime.month().day()) ?? metrics.start.widgetKey
        let end = metrics.end.date()?.formatted(.dateTime.month().day()) ?? metrics.end.widgetKey
        return start + "–" + end
    }

    private func trend(_ review: PeriodReview) -> some View {
        let calendar = QuestDay.calendar
        let monthly = review.period == .yearly
        let buckets = Dictionary(grouping: review.current.days) { row in
            let day = row.day.date(in: calendar) ?? .now
            return monthly ? (calendar.dateInterval(of: .month, for: day)?.start ?? day) : day
        }
        return Chart(buckets.keys.sorted(), id: \.self) { date in
            let rows = buckets[date] ?? []
            let done = rows.reduce(0) { $0 + $1.completed }
            let planned = rows.reduce(0) { $0 + $1.planned }
            BarMark(x: .value("Date", date, unit: monthly ? .month : .day),
                    y: .value("Completion", planned > 0 ? Double(done) / Double(planned) : 0))
                .accessibilityLabel(Text(date, format: .dateTime.month().day()))
                .accessibilityValue(Text("\(done) of \(planned)"))
        }
        .chartYScale(domain: 0.0...1.0)
        .frame(height: 165)
    }

    @ViewBuilder
    private func breakdown(_ title: String, entries: [ReviewBreakdown]) -> some View {
        if !entries.isEmpty {
            Section(title) {
                ForEach(entries) { entry in LabeledContent(entry.name, value: studyClock(entry.seconds)) }
            }
        }
    }

    @ViewBuilder
    private func deadlines(_ review: PeriodReview) -> some View {
        if !review.current.missed.isEmpty {
            Section("Missed deadlines") { ForEach(review.current.missed) { goalRow($0) } }
        }
        if !review.upcoming.isEmpty {
            Section("Upcoming deadlines") { ForEach(review.upcoming) { goalRow($0) } }
        }
    }

    private func deadlineLabel(_ goal: ReviewMissedGoal) -> some View {
        LabeledContent(goal.name) {
            if let date = goal.deadline.date() { Text(date, format: .dateTime.month().day()) }
        }
    }

    private func goalRow(_ goal: ReviewMissedGoal) -> some View {
        let book = model.profile.questBook
        return Group {
            if book.quests.contains(where: { $0.id == goal.id }) {
                NavigationLink { QuestDetail(model: model, id: goal.id) } label: { deadlineLabel(goal) }
            } else if let project = book.allProjects.first(where: { $0.id == goal.id || $0.milestones.contains { $0.id == goal.id } }) {
                NavigationLink { ProjectDetail(model: model, id: project.id) } label: { deadlineLabel(goal) }
            } else {
                deadlineLabel(goal)
            }
        }
    }
}

private struct ReviewCSV: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let content = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = content
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
