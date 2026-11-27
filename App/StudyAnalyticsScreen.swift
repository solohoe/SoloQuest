import Charts
import SwiftUI

private enum StudyRange: String, CaseIterable, Identifiable {
    case day, week, month, year, lifetime
    var id: Self { self }
    var title: String { rawValue.capitalized }

    var component: Calendar.Component? {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        case .lifetime: nil
        }
    }

    var chartUnit: Calendar.Component { self == .year || self == .lifetime ? .month : .day }
}

private struct SkillTime: Identifiable {
    let skill: Skill
    let seconds: Int
    var id: UUID { skill.id }
}

private enum FocusAnalyticsScope: String, CaseIterable, Identifiable {
    case study = "Study"
    case tasks = "Task focus"
    case all = "All focus"
    var id: Self { self }

    func includes(_ session: StudySession) -> Bool {
        switch self {
        case .study: session.taskFocus == nil
        case .tasks: session.taskFocus != nil
        case .all: true
        }
    }
}

struct StudyAnalyticsScreen: View {
    @ObservedObject var model: ProfileModel
    @State private var focusScope: FocusAnalyticsScope = .study
    @State private var scope: StudyRange = .week
    @State private var reference = Date.now
    @State private var subjectID: UUID?

    private var calendar: Calendar { QuestDay.calendar }

    var body: some View {
        let book = model.profile.study
        let sessions = filtered(book.sessions.filter { focusScope.includes($0) })
        let total = sessions.reduce(0) { $0 + $1.seconds }
        let bySkill = model.profile.progression.skills.map { skill in
            SkillTime(skill: skill, seconds: sessions.filter { ($0.weights[skill.id] ?? 0) > 0 }.reduce(0) { $0 + $1.seconds })
        }

        List {
            filters(book)
            Section("Focus time") {
                LabeledContent("Total", value: studyClock(total))
                LabeledContent("Sessions", value: sessions.count.formatted())
                LabeledContent("Average", value: studyClock(total / max(1, sessions.count)))
                LabeledContent("Longest", value: studyClock(sessions.map(\.seconds).max() ?? 0))
                LabeledContent("Current daily study streak", value: studyStreak(book.sessions.filter { $0.taskFocus == nil }).formatted())
                LabeledContent("Session XP", value: sessions.reduce(0) { $0 + $1.reward.xp }.formatted())
                LabeledContent("Session gold", value: sessions.reduce(0) { $0 + $1.reward.gold }.formatted())
            }
            Section("Focus by date") {
                if sessions.isEmpty {
                    Text("No sessions in this period.").foregroundStyle(.secondary)
                } else {
                    chart(sessions)
                }
            }
            if focusScope == .study && (scope == .week || scope == .month) {
                Section("Study target") {
                    let target = targetMinutes(book)
                    if target > 0 {
                        ProgressView(value: min(Double(target), Double(total) / 60), total: Double(target)) {
                            Text("\(total / 60) of \(target) minutes")
                        }
                    } else {
                        Text("Set targets in Subjects and goals.").foregroundStyle(.secondary)
                    }
                }
            }
            Section("By subject") {
                let unnamed = sessions.filter { $0.subjectID == nil }.reduce(0) { $0 + $1.seconds }
                if unnamed > 0 { LabeledContent("No subject", value: studyClock(unnamed)) }
                ForEach(book.subjects) { subject in
                    let seconds = sessions.filter { $0.subjectID == subject.id }.reduce(0) { $0 + $1.seconds }
                    if seconds > 0 { LabeledContent(subject.name, value: studyClock(seconds)) }
                }
            }
            Section("By skill") {
                ForEach(bySkill.filter { $0.seconds > 0 }) { item in
                    LabeledContent(item.skill.name, value: studyClock(item.seconds))
                }
                if bySkill.contains(where: { $0.seconds > 0 }) {
                    Text("A session counts toward every skill it trained.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Study analytics")
    }

    private func filters(_ book: StudyBook) -> some View {
        Section {
            Picker("Session type", selection: $focusScope) {
                ForEach(FocusAnalyticsScope.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Period", selection: $scope) {
                ForEach(StudyRange.allCases) { Text($0.title).tag($0) }
            }
            if scope != .lifetime {
                DatePicker("Date in period", selection: $reference, in: ...Date.now, displayedComponents: .date)
            }
            Picker("Subject", selection: $subjectID) {
                Text("All subjects").tag(UUID?.none)
                ForEach(book.subjects) { Text($0.name).tag(Optional($0.id)) }
            }
        }
    }

    private func filtered(_ sessions: [StudySession]) -> [StudySession] {
        let interval = scope.component.flatMap { calendar.dateInterval(of: $0, for: reference) }
        return sessions.filter { session in
            if let subjectID, session.subjectID != subjectID { return false }
            guard let interval else { return true }
            guard let date = session.day.date(in: calendar) else { return false }
            return date >= interval.start && date < interval.end
        }
    }

    private func chart(_ sessions: [StudySession]) -> some View {
        let groups = Dictionary(grouping: sessions) { session in
            let date = session.day.date(in: calendar) ?? session.ended
            return calendar.dateInterval(of: scope.chartUnit, for: date)?.start ?? date
        }
        return Chart(groups.keys.sorted(), id: \.self) { date in
            let seconds = (groups[date] ?? []).reduce(0) { $0 + $1.seconds }
            BarMark(x: .value("Date", date, unit: scope.chartUnit),
                    y: .value("Minutes", Double(seconds) / 60))
                .accessibilityLabel(Text(date.formatted(date: .abbreviated, time: .omitted)))
        }
        .frame(height: 180)
    }

    private func targetMinutes(_ book: StudyBook) -> Int {
        if let subjectID, let subject = book.subjects.first(where: { $0.id == subjectID }) {
            return scope == .week ? subject.weeklyMinutes : subject.monthlyMinutes
        }
        return scope == .week ? book.settings.weeklyMinutes : book.settings.monthlyMinutes
    }

    private func studyStreak(_ sessions: [StudySession]) -> Int {
        let days = Set(sessions.filter { $0.seconds >= 60 }.map(\.day))
        var date = calendar.startOfDay(for: .now)
        if !days.contains(QuestDay(date, calendar: calendar)),
           let yesterday = calendar.date(byAdding: .day, value: -1, to: date) {
            date = yesterday
        }
        var count = 0
        while days.contains(QuestDay(date, calendar: calendar)),
              let yesterday = calendar.date(byAdding: .day, value: -1, to: date), yesterday < date {
            count += 1
            date = yesterday
        }
        return count
    }
}
