import SwiftUI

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

    var body: some View {
        let book = model.profile.questBook
        let status = book.record(for: quest, on: day)?.status ?? .open
        let scheduled = quest.isScheduled(on: day)
        let canToggle = scheduled && (status != .open || book.ready(quest, on: day))
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) { _ = model.toggleTask(quest, on: day) }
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
