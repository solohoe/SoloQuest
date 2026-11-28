import SwiftUI
import UIKit

extension ProfileModel {
    /// Completes or reopens a task occurrence in one tap. Blocked tasks report why through the usual alert.
    @discardableResult
    func toggleTask(_ quest: Quest, on day: QuestDay) -> Bool {
        let status = profile.questBook.record(for: quest, on: day)?.status ?? .open
        return changeQuests { try $0.setStatus(status == .open ? .complete : .open, for: quest.id) }
    }

    /// Moves today's unfinished work to tomorrow, keeping its progress.
    @discardableResult
    func continueTomorrow(_ quest: Quest, from day: QuestDay) -> Bool {
        guard let date = day.date(), let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: date) else { return false }
        return changeQuests { try $0.moveTask(quest.id, from: day, to: QuestDay(tomorrow), reason: .continueWork) }
    }

    /// Schedules a fresh copy for tomorrow without moving today's progress.
    @discardableResult
    func repeatTomorrow(_ quest: Quest, from day: QuestDay) -> Bool {
        guard let date = day.date(), let tomorrow = QuestDay.calendar.date(byAdding: .day, value: 1, to: date) else { return false }
        return changeQuests { _ = try $0.repeatTask(quest.id, on: QuestDay(tomorrow), today: day) }
    }
}

extension Quest {
    var flagged: Bool { priority || priorityLevel == .high || priorityLevel == .critical }
}

/// A checklist row with a one-tap completion circle and a link to the task's details.
struct TaskCheckRow: View {
    @ObservedObject var model: ProfileModel
    let quest: Quest
    let day: QuestDay
    @AppStorage("feedback.haptics") private var haptics = true

    var body: some View {
        let book = model.profile.questBook
        let status = book.record(for: quest, on: day)?.status ?? .open
        let scheduled = quest.isScheduled(on: day)
        let canToggle = scheduled && (status != .open || book.ready(quest, on: day))
        HStack(spacing: 12) {
            Button {
                let completing = status == .open
                let saved = withAnimation(.snappy) { model.toggleTask(quest, on: day) }
                if saved && completing && haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            } label: {
                Image(systemName: symbol(status))
                    .font(.title2)
                    .foregroundStyle(status == .complete ? Color.accentColor : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .disabled(!canToggle)
            .accessibilityLabel(status == .complete ? "Reopen \(quest.title)" : "Complete \(quest.title)")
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
                    }
                    if let detail = detail(status: status, book: book, scheduled: scheduled, canToggle: canToggle) {
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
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
        if status != .open && status != .complete { parts.append(status.rawValue.capitalized) }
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
        if scheduled && status == .open && !canToggle { parts.append("Finish its steps first") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Continue, repeat and reschedule swipe actions shared by the Home and Tasks checklists.
struct TaskSwipeActions: ViewModifier {
    @ObservedObject var model: ProfileModel
    let quest: Quest
    let day: QuestDay
    @Binding var moving: QuestMoveDraft?

    func body(content: Content) -> some View {
        let book = model.profile.questBook
        let open = quest.period == .daily && quest.isScheduled(on: day) &&
            (book.record(for: quest, on: day)?.status ?? .open) == .open
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if open {
                    Button("Tomorrow", systemImage: "arrow.forward") { model.continueTomorrow(quest, from: day) }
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
                if open {
                    Button("Continue tomorrow", systemImage: "arrow.forward") { model.continueTomorrow(quest, from: day) }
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
            }
    }
}

extension View {
    func taskSwipeActions(model: ProfileModel, quest: Quest, day: QuestDay, moving: Binding<QuestMoveDraft?>) -> some View {
        modifier(TaskSwipeActions(model: model, quest: quest, day: day, moving: moving))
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
            quest.measure != .checklist || quest.parentID != nil || quest.paused || quest.unfinishedPolicy != nil ||
            !(quest.prerequisiteIDs ?? []).isEmpty || quest.urgentOverride != nil || quest.importantOverride != nil
    }
}
