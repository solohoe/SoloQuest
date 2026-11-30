import SwiftUI

private enum CalendarViewChoice: String, CaseIterable, Identifiable {
    case day, week, month, agenda
    var id: Self { self }
}

struct CalendarScreen: View {
    @ObservedObject var model: ProfileModel
    var projectID: UUID?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection = QuestDay()
    @State private var mode: CalendarViewChoice = .week
    @State private var editing: TimeBlock?

    private var book: QuestBook { model.profile.questBook }
    private var calendar: Calendar { QuestDay.calendar }

    var body: some View {
        List {
            Section {
                if projectID == nil { LifeProfileMenu(model: model) }
                if dynamicTypeSize.isAccessibilitySize { viewPicker.pickerStyle(.menu) }
                else { viewPicker.pickerStyle(.segmented) }
                dateControls
                if mode == .week || mode == .month { grid }
            }
            if mode == .agenda {
                ForEach(agendaDays, id: \.self) { day in
                    daySections(book.calendarPlan(on: day, projectID: projectID), showDate: true)
                }
            } else {
                daySections(book.calendarPlan(on: selection, projectID: projectID), showDate: false)
            }
        }
        .navigationTitle(projectID == nil ? "Calendar" : "Project calendar")
        .toolbar {
            Button("New time block", systemImage: "plus") { newBlock(on: selection) }
        }
        .sheet(item: $editing) { block in
            TimeBlockEditor(model: model, initial: block, restrictedProjectID: projectID)
        }
    }

    private var viewPicker: some View {
        Picker("Calendar view", selection: $mode) {
            ForEach(CalendarViewChoice.allCases) { Text($0.rawValue.capitalized).tag($0) }
        }
    }

    private var dateControls: some View {
        HStack {
            Button("Previous", systemImage: "chevron.left") { shift(-1) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
            DatePicker("Calendar date", selection: Binding(
                get: { selection.date(in: calendar) ?? .now },
                set: { selection = QuestDay($0, calendar: calendar) }
            ), displayedComponents: .date)
            .labelsHidden()
            Button("Next", systemImage: "chevron.right") { shift(1) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
            Spacer()
            Button("Today") { selection = QuestDay() }.buttonStyle(.borderless)
        }
    }

    private var grid: some View {
        let dates = gridDates
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 18)), count: 7), spacing: 5) {
            ForEach(0..<7) { index in
                Text(symbols[(calendar.firstWeekday - 1 + index) % 7]).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(dates, id: \.self) { day in dayTile(day) }
        }
    }

    private func dayTile(_ day: QuestDay) -> some View {
        let plan = book.calendarPlan(on: day, projectID: projectID)
        let selected = day == selection
        let date = day.date(in: calendar)
        return Button {
            selection = day
        } label: {
            VStack(spacing: 2) {
                Text(day.day.formatted()).font(.subheadline.weight(selected ? .bold : .regular))
                HStack(spacing: 3) {
                    if !plan.blocks.isEmpty { Circle().fill(.tint).frame(width: 4, height: 4) }
                    if !plan.deadlines.isEmpty { Circle().fill(.orange).frame(width: 4, height: 4) }
                }
                .frame(height: 5)
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Color.accentColor.opacity(0.15) : .clear, in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            .foregroundStyle(mode == .month && day.month != selection.month ? .secondary : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date?.formatted(date: .complete, time: .omitted) ?? day.widgetKey)
        .accessibilityValue("\(plan.blocks.count) blocks, \(plan.deadlines.count) deadlines")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .dropDestination(for: String.self) { values, _ in
            guard let id = values.first.flatMap(UUID.init(uuidString:)),
                  let task = book.quests.first(where: { $0.id == id }),
                  projectID == nil || task.projectID == projectID else { return false }
            selection = day
            newBlock(on: day, task: task)
            return true
        }
    }

    private var agendaDays: [QuestDay] {
        guard let base = selection.date(in: calendar) else { return [selection] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: base) }
            .map { QuestDay($0, calendar: calendar) }
    }

    private var gridDates: [QuestDay] {
        guard let date = selection.date(in: calendar) else { return [selection] }
        if mode == .week, let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start {
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
                .map { QuestDay($0, calendar: calendar) }
        }
        guard let month = calendar.dateInterval(of: .month, for: date),
              let start = calendar.dateInterval(of: .weekOfYear, for: month.start)?.start,
              let last = calendar.date(byAdding: .day, value: -1, to: month.end),
              let stop = calendar.dateInterval(of: .weekOfYear, for: last)?.end else { return [selection] }
        let count = calendar.dateComponents([.day], from: start, to: stop).day ?? 0
        return (0..<max(0, count)).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
            .map { QuestDay($0, calendar: calendar) }
    }

    private func shift(_ amount: Int) {
        guard let date = selection.date(in: calendar) else { return }
        let component: Calendar.Component = mode == .month ? .month : mode == .day ? .day : .weekOfYear
        if let next = calendar.date(byAdding: component, value: amount, to: date) {
            selection = QuestDay(next, calendar: calendar)
        }
    }

    @ViewBuilder
    private func daySections(_ plan: CalendarDayPlan, showDate: Bool) -> some View {
        Section(showDate ? (plan.day.date()?.formatted(date: .abbreviated, time: .omitted) ?? plan.day.widgetKey) : "Time blocks") {
            if plan.blocks.isEmpty { Text("No time blocks.").foregroundStyle(.secondary) }
            ForEach(plan.blocks) { block in
                Button { editing = block } label: { blockLabel(block, day: plan.day).contentShape(.rect) }
                    .buttonStyle(.plain)
            }
        }
        let external = model.profile.questBook.externalEvents(on: plan.day)
        if !external.isEmpty {
            Section("From Calendar") {
                ForEach(external) { event in
                    LabeledContent {
                        if event.allDay {
                            Text("All day")
                        } else {
                            Text("\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                        }
                    } label: {
                        Text(event.title)
                        Text(event.calendarTitle)
                    }
                }
            }
        }
        if !plan.deadlines.isEmpty {
            Section("Deadlines") {
                ForEach(plan.deadlines) { deadline in
                    if let id = deadline.questID {
                        NavigationLink { QuestDetail(model: model, id: id) } label: { deadlineLabel(deadline) }
                    } else {
                        deadlineLabel(deadline)
                    }
                }
            }
        }
        if !plan.unscheduled.isEmpty {
            Section("Unscheduled tasks") {
                ForEach(plan.unscheduled) { task in
                    HStack {
                        NavigationLink {
                            QuestDetail(model: model, id: task.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title)
                                if let estimate = task.estimatedMinutes, estimate > 0 {
                                    Text("\(estimate) min estimated").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Button("Schedule \(task.title)", systemImage: "calendar.badge.plus") {
                            newBlock(on: plan.day, task: task)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                    .draggable(task.id.uuidString)
                }
            }
        }
    }

    private func blockLabel(_ block: TimeBlock, day: QuestDay) -> some View {
        let task = book.quests.first { $0.id == block.taskID }
        let scope = task?.lifeProfileID ?? block.lifeProfileID
        let life = book.lifeWorkspace.profiles.first { $0.id == scope }
        let tracked = task.map { model.profile.study.trackedSeconds(for: $0.id, on: day) } ?? 0
        return HStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 2).fill(blockColor(life?.color)).frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(block.title).font(.headline)
                HStack(spacing: 5) {
                    if let start = TimeBlock.clock(block.startMinute, on: day),
                       let end = TimeBlock.clock(block.startMinute + block.minutes, on: day) {
                        Text(start, format: .dateTime.hour().minute())
                        Text("–")
                        Text(end, format: .dateTime.hour().minute())
                    }
                    Text("· \(block.minutes) min")
                }
                .font(.caption).foregroundStyle(.secondary)
                if let life { Text(life.name).font(.caption).foregroundStyle(.secondary) }
                if tracked > 0 { Text("\(studyClock(tracked)) tracked").font(.caption).foregroundStyle(.secondary) }
                if block.recurrence != .once {
                    Label(block.recurrence.title, systemImage: "repeat").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func deadlineLabel(_ deadline: CalendarDeadline) -> some View {
        Label {
            LabeledContent(deadline.title, value: deadline.label)
        } icon: { Image(systemName: "flag") }
    }

    private func blockColor(_ color: String?) -> Color {
        switch color {
        case "orange": .orange
        case "purple": .purple
        case "green": .green
        default: .accentColor
        }
    }

    private func newBlock(on day: QuestDay, task: Quest? = nil) {
        let estimate = min(8 * 60, max(5, task?.estimatedMinutes ?? 30))
        editing = TimeBlock(title: task?.title ?? "", day: day, minutes: estimate, taskID: task?.id,
                            projectID: task?.projectID ?? projectID,
                            lifeProfileID: task?.lifeProfileID ?? book.activeLifeProfile?.id)
    }
}
