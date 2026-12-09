import SwiftUI
import UIKit

extension ProfileModel {
    /// Deletes a task everywhere. Its history stays, so XP and gold already earned from it are kept.
    @discardableResult
    func deleteTask(_ quest: Quest) -> Bool {
        let deleted = changeGame { try $0.deleteTask(quest.id) }
        if deleted { refreshQuestReminders() }
        return deleted
    }

    /// Completes or reopens a task occurrence in one tap. Blocked tasks report why through the usual alert.
    @discardableResult
    func toggleTask(_ quest: Quest, on day: QuestDay) -> Bool {
        let status = profile.questBook.record(for: quest, on: day)?.status ?? .open
        return changeQuests { try $0.setStatus(status == .open ? .complete : .open, for: quest.id) }
    }

    /// Continues unfinished work on the next day, keeping its progress. Today's task stays on today until the day
    /// ends, so you can still finish it; an earlier day's task moves straight away.
    @discardableResult
    func continueTomorrow(_ quest: Quest, from day: QuestDay) -> Bool {
        if day >= QuestDay() {
            let on = !profile.questBook.continuesTomorrow(quest, on: day)
            return withAnimation { changeQuests { try $0.setContinuesTomorrow(on, taskID: quest.id, on: day) } }
        }
        guard let date = day.date(), let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: date) else { return false }
        return changeQuests { try $0.moveTask(quest.id, from: day, to: QuestDay(tomorrow), reason: .continueWork) }
    }

    /// Chooses whether a task shows on the Home Screen and Lock Screen widgets.
    @discardableResult
    func setShowOnWidgets(_ on: Bool, for quest: Quest) -> Bool {
        changeQuests { try $0.setShowOnWidgets(on, taskID: quest.id) }
    }

    /// Moves a task within a visible list and saves the result as your task order.
    @discardableResult
    func shiftTask(_ quest: Quest, in order: [UUID], to position: TaskShift) -> Bool {
        withAnimation { changeQuests { _ = $0.shiftTask(quest.id, in: order, to: position) } }
    }

    /// Turns on or off carrying a task forward each day until it is checked off.
    @discardableResult
    func setKeepsUntilDone(_ on: Bool, for quest: Quest) -> Bool {
        changeQuests { try $0.setKeepsUntilDone(on, forTask: quest.id) }
    }

    /// Schedules a fresh copy for tomorrow without moving today's progress.
    @discardableResult
    func repeatTomorrow(_ quest: Quest, from day: QuestDay) -> Bool {
        guard let date = day.date(), let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: date) else { return false }
        return changeQuests { _ = try $0.repeatTask(quest.id, on: QuestDay(tomorrow), today: day) }
    }
}

/// A checklist row with a one-tap completion circle and a link to the task's details.
struct TaskCheckRow: View {
    @ObservedObject var model: ProfileModel
    let quest: Quest
    let day: QuestDay
    @AppStorage("feedback.haptics") private var haptics = true
    @State private var focusing = false

    var body: some View {
        let book = model.profile.questBook
        let status = book.record(for: quest, on: day)?.status ?? .open
        let scheduled = quest.isScheduled(on: day)
        let canToggle = scheduled && (status != .open || book.ready(quest, on: day))
        let goal = quest.timeGoalMinutes
        let doneMinutes = NSDecimalNumber(decimal: book.total(for: quest, on: day)).intValue
        let startsTimer = goal != nil && status == .open && scheduled && !canToggle
        HStack(spacing: 12) {
            Button {
                if startsTimer, let goal {
                    startTimer(remaining: max(5, goal - doneMinutes))
                    return
                }
                let completing = status == .open
                let saved = withAnimation(.snappy) { model.toggleTask(quest, on: day) }
                if saved && completing && haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            } label: {
                if startsTimer, let goal {
                    TimeGoalRing(fraction: Double(min(doneMinutes, goal)) / Double(max(1, goal)))
                } else {
                    Image(systemName: symbol(status))
                        .font(.title2)
                        .foregroundStyle(status == .complete ? Color.accentColor : Color.secondary)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .buttonStyle(.borderless)
            .disabled(!(canToggle || startsTimer))
            .accessibilityLabel(startsTimer ? "Start timer for \(quest.title), \(doneMinutes) of \(goal ?? 0) minutes done"
                                : status == .complete ? "Reopen \(quest.title)" : "Complete \(quest.title)")
            NavigationLink {
                QuestDetail(model: model, id: quest.id)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(quest.title)
                            .strikethrough(status == .complete)
                            .foregroundStyle(status == .open ? Color.primary : Color.secondary)
                        if quest.flagged && status == .open {
                            Image(systemName: "flag.fill").font(.caption).foregroundStyle(.orange)
                                .accessibilityLabel("Priority")
                        }
                        if status == .open && book.keepsUntilDone(quest) {
                            Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                                .accessibilityLabel("Kept until done")
                        }
                        if quest.showOnWidgets == true {
                            Image(systemName: "apps.iphone").font(.caption2).foregroundStyle(.secondary)
                                .accessibilityLabel("Shown on widgets")
                        }
                    }
                    let skills = quest.trainedSkills(in: model.profile.progression)
                    let info = detail(status: status, book: book, scheduled: scheduled, canToggle: canToggle)
                    if !skills.isEmpty || info != nil {
                        HStack(spacing: 6) {
                            SkillTag(skills: skills)
                            if let info { Text(info).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $focusing) { TaskFocusScreen(model: model, taskID: quest.id) }
    }

    /// Opens Focus Mode with a countdown for the minutes still needed, or reopens a session already running for this task.
    private func startTimer(remaining: Int) {
        if model.profile.study.active?.plan.taskFocus?.taskID == quest.id || model.startTaskFocus(quest.id, mode: .countdown, minutes: remaining) {
            focusing = true
        }
    }

    private func symbol(_ status: QuestStatus) -> String {
        switch status {
        case .complete: "checkmark.circle.fill"
        case .open: "circle"
        default: "minus.circle"
        }
    }

    private func detail(status: QuestStatus, book: QuestBook, scheduled: Bool, canToggle: Bool) -> String? {
        var parts: [String] = []
        if let time = quest.time, quest.period == .daily,
           let date = QuestDay.calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: .now) {
            parts.append(date.formatted(date: .omitted, time: .shortened))
        }
        if quest.period == .daily && quest.recurrence != .once && status != .excused {
            let streak = book.currentStreak(for: quest, through: day)
            if streak >= 2 { parts.append("🔥 \(streak)") }
        }
        if status != .open && status != .complete { parts.append(status.rawValue.capitalized) }
        if status == .open && book.continuesTomorrow(quest, on: day) { parts.append("Continues tomorrow if unfinished") }
        if status == .open, let origin = book.carriedFrom(quest, on: day), let days = origin.distance(to: day), days > 0,
           let date = origin.date() {
            parts.append("Carried \(days) \(days == 1 ? "day" : "days") · since \(date.formatted(.dateTime.month(.abbreviated).day()))")
        }
        if quest.paused { parts.append("Paused") } else if !scheduled && quest.period == .daily { parts.append("Not scheduled today") }
        if let project = book.project(for: quest) { parts.append(project.name) }
        if quest.measure.usesAmount {
            let unit = quest.unit.isEmpty ? "" : " " + quest.unit
            parts.append("\(book.total(for: quest, on: day).formatted()) / \(quest.target.formatted())\(unit)")
        } else if !quest.subtasks.isEmpty {
            let done = book.record(for: quest, on: day)?.checked.count ?? 0
            parts.append("\(done)/\(quest.subtasks.count) steps")
        }
        if let minutes = quest.estimatedMinutes, minutes > 0, status == .open { parts.append("\(minutes) min") }
        if let deadline = quest.deadline, quest.period != .daily, let remaining = day.distance(to: deadline), status == .open {
            parts.append(remaining < 0 ? "Overdue" : remaining == 0 ? "Due today" : "Due in \(remaining) days")
        }
        if scheduled && status == .open && !canToggle {
            if quest.measure == .subtasks || (!quest.measure.usesAmount && !quest.subtasks.isEmpty) {
                parts.append("Finish its steps first")
            } else if quest.measure.usesAmount && quest.measure != .duration {
                parts.append("Log progress in details")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

enum TaskDeletionCopy {
    static let message = "It disappears from every list and stops repeating. XP and gold you already earned from it are kept."
}

/// Delete, continue, repeat and reschedule swipe actions shared by the Home and Tasks checklists.
struct TaskSwipeActions: ViewModifier {
    @ObservedObject var model: ProfileModel
    let quest: Quest
    let day: QuestDay
    @Binding var moving: QuestMoveDraft?
    /// The visible list this row belongs to, when it can be reordered.
    var order: [UUID]? = nil
    @State private var confirmingDelete = false

    func body(content: Content) -> some View {
        let book = model.profile.questBook
        let open = quest.period == .daily && quest.isScheduled(on: day) &&
            (book.record(for: quest, on: day)?.status ?? .open) == .open
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                // Not a destructive role, so the row stays put until the deletion is confirmed.
                Button("Delete", systemImage: "trash") { confirmingDelete = true }
                    .tint(.red)
                if open {
                    let continuing = book.continuesTomorrow(quest, on: day)
                    Button(continuing ? "Stay" : "Tomorrow", systemImage: continuing ? "arrow.uturn.backward" : "arrow.forward") {
                        model.continueTomorrow(quest, from: day)
                    }
                    .tint(.indigo)
                    Button("Reschedule", systemImage: "calendar") {
                        moving = QuestMoveDraft(quest: quest, source: day, reason: .reschedule)
                    }
                    .tint(.orange)
                }
                if quest.period == .daily {
                    Button("Repeat", systemImage: "repeat") { model.repeatTomorrow(quest, from: day) }
                        .tint(.blue)
                }
            }
            .contextMenu {
                if let order, order.count > 1, let index = order.firstIndex(of: quest.id) {
                    if index > 0 {
                        Button("Move to top", systemImage: "arrow.up.to.line") { model.shiftTask(quest, in: order, to: .top) }
                        Button("Move up", systemImage: "arrow.up") { model.shiftTask(quest, in: order, to: .up) }
                    }
                    if index < order.count - 1 {
                        Button("Move down", systemImage: "arrow.down") { model.shiftTask(quest, in: order, to: .down) }
                    }
                    Divider()
                }
                if quest.period == .daily {
                    let keeps = book.keepsUntilDone(quest)
                    Button(keeps ? "Stop keeping until done" : "Keep until done",
                           systemImage: keeps ? "pin.slash" : "pin") {
                        model.setKeepsUntilDone(!keeps, for: quest)
                    }
                }
                if quest.period == .daily {
                    let shown = quest.showOnWidgets == true
                    Button(shown ? "Remove from widgets" : "Show on widgets",
                           systemImage: shown ? "rectangle.slash" : "apps.iphone") {
                        model.setShowOnWidgets(!shown, for: quest)
                    }
                }
                if open {
                    if book.continuesTomorrow(quest, on: day) {
                        Button("Don’t continue tomorrow", systemImage: "arrow.uturn.backward") { model.continueTomorrow(quest, from: day) }
                    } else {
                        Button("Continue tomorrow", systemImage: "arrow.forward") { model.continueTomorrow(quest, from: day) }
                    }
                    Button("Continue on another date", systemImage: "calendar.badge.clock") {
                        moving = QuestMoveDraft(quest: quest, source: day, reason: .continueWork)
                    }
                    Button("Reschedule", systemImage: "calendar") {
                        moving = QuestMoveDraft(quest: quest, source: day, reason: .reschedule)
                    }
                }
                if quest.period == .daily {
                    Button("Repeat tomorrow", systemImage: "repeat") { model.repeatTomorrow(quest, from: day) }
                    Button("Save as template", systemImage: "bookmark") {
                        _ = model.changeQuests { _ = try $0.saveTemplate(for: quest.id) }
                    }
                }
                Divider()
                Button("Delete task", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            }
            .confirmationDialog("Delete \u{201C}\(quest.title)\u{201D}?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete task", role: .destructive) { model.deleteTask(quest) }
            } message: {
                Text(TaskDeletionCopy.message)
            }
    }
}

extension View {
    func taskSwipeActions(model: ProfileModel, quest: Quest, day: QuestDay, moving: Binding<QuestMoveDraft?>,
                          order: [UUID]? = nil) -> some View {
        modifier(TaskSwipeActions(model: model, quest: quest, day: day, moving: moving, order: order))
    }
}

/// Remembers the difficulty and skill split of the last new task, so rewards need no setup per task.
enum TaskDefaults {
    private static let key = "tasks.defaults"

    private struct Stored: Codable {
        var difficulty: QuestDifficulty
        var weights: [UUID: Int]
    }

    static func remember(_ quest: Quest) {
        let stored = Stored(difficulty: quest.difficulty, weights: quest.skillWeights ?? [:])
        if let data = try? JSONEncoder().encode(stored) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// Skips skills that were archived or removed, and splits that no longer total 100%.
    static func apply(to quest: inout Quest, skills: [Skill]) {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stored = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        quest.difficulty = stored.difficulty
        let active = Set(skills.filter { !$0.archived }.map(\.id))
        if !stored.weights.isEmpty, stored.weights.keys.allSatisfy(active.contains),
           stored.weights.values.reduce(0, +) == 100 {
            quest.skillWeights = stored.weights
        }
    }

    static func usesAdvancedOptions(_ quest: Quest) -> Bool {
        quest.customXP != nil || quest.customGold != nil || (quest.healthReward ?? 0) > 0 ||
            (quest.measure != .checklist && quest.measure != .duration) || quest.parentID != nil || quest.paused ||
            (quest.unfinishedPolicy.map { [.skip, .excuse, .nextScheduled].contains($0) } ?? false) ||
            !(quest.prerequisiteIDs ?? []).isEmpty || quest.urgentOverride != nil || quest.importantOverride != nil
    }
}

/// Streaks and a 12-week heatmap for a repeating task, with the newest week on the right.
struct HabitSection: View {
    let stats: HabitStats
    let today: QuestDay

    var body: some View {
        Section("Consistency") {
            HStack {
                stat("\(stats.current)", "Current streak")
                Divider()
                stat("\(stats.best)", "Best streak")
                Divider()
                stat(stats.scheduledLast30 == 0 ? "–" : "\(stats.doneLast30 * 100 / stats.scheduledLast30)%", "Last 30 days")
            }
            heatmap
                .accessibilityElement()
                .accessibilityLabel("Done on \(stats.days.values.filter { $0 == .done }.count) of the last \(stats.days.values.filter { $0 == .done || $0 == .missed }.count) scheduled days")
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var heatmap: some View {
        let calendar = QuestDay.calendar
        let todayDate = today.date(in: calendar) ?? .now
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: todayDate)?.start ?? todayDate
        let firstColumn = calendar.date(byAdding: .weekOfYear, value: -11, to: weekStart) ?? weekStart
        return HStack(spacing: 3) {
            ForEach(0..<12, id: \.self) { week in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { offset in
                        let date = calendar.date(byAdding: .day, value: week * 7 + offset, to: firstColumn) ?? firstColumn
                        RoundedRectangle(cornerRadius: 2)
                            .fill(color(for: stats.days[QuestDay(date, calendar: calendar)], future: date > todayDate))
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func color(for state: HabitDay?, future: Bool) -> Color {
        if future { return .clear }
        switch state {
        case .done: return .accentColor
        case .missed: return .red.opacity(0.35)
        case .excused: return .secondary.opacity(0.35)
        case .pending: return .accentColor.opacity(0.3)
        default: return .secondary.opacity(0.12)
        }
    }
}

/// A circle that fills as time is logged toward a task's time goal, with a play symbol to start the timer.
struct TimeGoalRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.35), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "play.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(Color.accentColor)
        }
        .frame(width: 22, height: 22)
        .padding(1)
    }
}
