import SwiftUI
import WidgetKit

private struct QuestEntry: TimelineEntry {
    let date: Date
    let data: WidgetQuestData?
}

private struct QuestProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuestEntry {
        QuestEntry(date: .now, data: WidgetQuestData(profile: Profile(), at: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (QuestEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuestEntry>) -> Void) {
        let entry = current()
        let calendar = QuestDay.calendar
        let midnight = calendar.dateInterval(of: .day, for: entry.date)?.end ?? entry.date.addingTimeInterval(3_600)
        let next = entry.data.map { min(midnight, $0.nextVisibilityChange ?? midnight) }
            ?? min(midnight, entry.date.addingTimeInterval(900))
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func current() -> QuestEntry {
        let now = Date.now
        let profile = try? ProfileStore.shared().read()
        return QuestEntry(date: now, data: profile.map { WidgetQuestData(profile: $0, at: now) })
    }
}

enum QuestWidgetVariant {
    case character, progress, next, checklist, today

    var kind: String {
        switch self {
        case .character: "SoloQuestCharacter"
        case .progress: "SoloQuestProgress"
        case .next: "SoloQuestNextQuest"
        case .checklist: "SoloQuestChecklist"
        case .today: "SoloQuestToday"
        }
    }

    var title: String {
        switch self {
        case .character: "SoloQuest Character"
        case .progress: "SoloQuest Daily Progress"
        case .next: "SoloQuest Next Task"
        case .checklist: "SoloQuest Checklist"
        case .today: "SoloQuest Today"
        }
    }

    var description: String {
        switch self {
        case .character: "See your character, level, health and daily progress."
        case .progress: "See how many of today’s tasks you’ve completed."
        case .next: "See the next daily task and complete it when ready."
        case .checklist: "Check off today’s tasks from your Home Screen or Lock Screen."
        case .today: "Today’s progress, study time, next deadline and tasks to check off."
        }
    }

    var families: [WidgetFamily] {
        switch self {
        case .character: [.systemSmall, .accessoryRectangular]
        case .progress: [.systemSmall, .accessoryCircular, .accessoryRectangular]
        case .next: [.systemSmall, .systemMedium, .accessoryRectangular]
        case .checklist: [.systemMedium, .systemLarge, .accessoryRectangular]
        case .today: [.systemMedium, .systemLarge]
        }
    }
}

protocol QuestWidgetDefinition {
    static var variant: QuestWidgetVariant { get }
}

enum CharacterWidgetDefinition: QuestWidgetDefinition { static let variant = QuestWidgetVariant.character }
enum ProgressWidgetDefinition: QuestWidgetDefinition { static let variant = QuestWidgetVariant.progress }
enum NextQuestWidgetDefinition: QuestWidgetDefinition { static let variant = QuestWidgetVariant.next }
enum ChecklistWidgetDefinition: QuestWidgetDefinition { static let variant = QuestWidgetVariant.checklist }
enum TodayWidgetDefinition: QuestWidgetDefinition { static let variant = QuestWidgetVariant.today }

struct DailyQuestWidget<Definition: QuestWidgetDefinition>: Widget {
    private var variant: QuestWidgetVariant { Definition.variant }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: variant.kind, provider: QuestProvider()) { entry in
            DailyQuestWidgetView(entry: entry, variant: variant)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: variant == .character ? "soloquest://character" : "soloquest://tasks"))
        }
        .configurationDisplayName(variant.title)
        .description(variant.description)
        .supportedFamilies(variant.families)
    }
}

private struct DailyQuestWidgetView: View {
    let entry: QuestEntry
    let variant: QuestWidgetVariant
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let data = entry.data {
            switch variant {
            case .character: character(data)
            case .progress: progress(data)
            case .next: nextQuest(data)
            case .checklist: checklist(data)
            case .today: today(data)
            }
        } else {
            Label("Open SoloQuest", systemImage: "flag").font(.caption)
        }
    }

    private func character(_ data: WidgetQuestData) -> some View {
        HStack(spacing: 6) {
            WidgetPortrait(appearance: data.appearance)
                .frame(width: family == .accessoryRectangular ? 26 : 34,
                       height: family == .accessoryRectangular ? 30 : 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(data.name).font(.caption.weight(.semibold)).lineLimit(1).privacySensitive()
                Text("Level \(data.level)").font(.caption2)
                if let health = data.health { Text("\(health) HP").font(.caption2) }
                Text("\(data.completed)/\(data.quests.count) tasks").font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func progress(_ data: WidgetQuestData) -> some View {
        let total = data.quests.count
        let fraction = total > 0 ? Double(data.completed) / Double(total) : 0
        if family == .accessoryCircular {
            Gauge(value: fraction, in: 0...1) {
                Text("Tasks")
            } currentValueLabel: {
                Text(total == 0 ? "–" : "\(Int(fraction * 100))").font(.caption2)
            }
            .gaugeStyle(.accessoryCircular)
            .accessibilityValue("\(data.completed) of \(total) complete")
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("Daily tasks").font(.caption.weight(.semibold))
                Text("\(data.completed) of \(total) complete").font(.caption2)
                if total > 0 {
                    ProgressView(value: fraction)
                    if family != .accessoryRectangular {
                        Text("Remaining: \(total - data.completed)").font(.caption2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func nextQuest(_ data: WidgetQuestData) -> some View {
        if let quest = data.next {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(quest.title).font(.caption.weight(.semibold)).lineLimit(2)
                    Text("\(quest.xp) XP").font(.caption2)
                    if !quest.skills.isEmpty { Text(quest.skills).font(.caption2).lineLimit(1) }
                }
                .privacySensitive()
                Spacer(minLength: 2)
                if quest.actionable { completion(quest, day: data.day) }
            }
        } else {
            Label(data.quests.isEmpty ? "No tasks today" : "All tasks complete", systemImage: "checkmark.circle")
                .font(.caption)
        }
    }

    private func today(_ data: WidgetQuestData) -> some View {
        let open = data.quests.filter { !$0.complete && !$0.skipped }
        let limit = family == .systemLarge ? 7 : 3
        let total = data.quests.count
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Today").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(total == 0 ? "–" : "\(data.completed)/\(total)").font(.title2.weight(.bold)).monospacedDigit()
                ProgressView(value: total == 0 ? 0 : Double(data.completed) / Double(total))
                Label("\(data.studySeconds / 3_600 > 0 ? "\(data.studySeconds / 3_600)h " : "")\(data.studySeconds % 3_600 / 60)m",
                      systemImage: "timer").font(.caption2)
                if let deadline = data.nextDeadline {
                    Label(deadline, systemImage: "flag").font(.caption2).lineLimit(2).privacySensitive()
                }
            }
            .frame(width: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                if open.isEmpty {
                    Label(total == 0 ? "No tasks today" : "All done", systemImage: "checkmark.circle").font(.caption)
                }
                ForEach(open.prefix(limit)) { quest in
                    HStack(spacing: 6) {
                        if quest.actionable {
                            completion(quest, day: data.day)
                        } else {
                            Image(systemName: "circle").foregroundStyle(.secondary).accessibilityLabel("Open in SoloQuest")
                        }
                        Text(quest.title).font(.caption).lineLimit(1).privacySensitive()
                    }
                }
                if open.count > limit { Text("+ \(open.count - limit) more").font(.caption2).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func checklist(_ data: WidgetQuestData) -> some View {
        if family == .accessoryRectangular {
            lockScreenChecklist(data)
        } else {
            homeChecklist(data)
        }
    }

    /// The next two open tasks with checkmarks. iOS asks you to unlock before a Lock Screen action runs.
    private func lockScreenChecklist(_ data: WidgetQuestData) -> some View {
        let open = data.quests.filter { !$0.complete && !$0.skipped }
        return VStack(alignment: .leading, spacing: 2) {
            Text("Tasks \(data.completed)/\(data.quests.count)").font(.caption2.weight(.semibold))
            if open.isEmpty {
                Label(data.quests.isEmpty ? "No tasks today" : "All done", systemImage: "checkmark.circle").font(.caption2)
            }
            ForEach(open.prefix(2)) { quest in
                HStack(spacing: 4) {
                    if quest.actionable {
                        completion(quest, day: data.day)
                    } else {
                        Image(systemName: "circle").accessibilityLabel("Open in SoloQuest")
                    }
                    Text(quest.title).font(.caption2).lineLimit(1).privacySensitive()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func homeChecklist(_ data: WidgetQuestData) -> some View {
        let limit = family == .systemLarge ? 8 : 3
        return VStack(alignment: .leading, spacing: 5) {
            Text("Daily tasks · \(data.completed)/\(data.quests.count)").font(.caption.weight(.semibold))
            if data.quests.isEmpty { Text("No tasks today").font(.caption2) }
            ForEach(data.quests.prefix(limit)) { quest in
                HStack {
                    Text(quest.title).font(.caption).lineLimit(1).privacySensitive()
                    Spacer()
                    if quest.actionable {
                        completion(quest, day: data.day)
                    } else {
                        Image(systemName: quest.complete ? "checkmark.circle.fill" : quest.skipped ? "minus.circle" : "circle")
                            .accessibilityLabel(quest.complete ? "Completed" : quest.skipped ? "Skipped" : "Open in SoloQuest")
                    }
                }
            }
            if data.quests.count > limit { Text("+ \(data.quests.count - limit) more").font(.caption2) }
        }
    }

    private func completion(_ quest: WidgetQuest, day: QuestDay) -> some View {
        Button(intent: CompleteWidgetQuest(questID: quest.id, day: day)) {
            Image(systemName: "checkmark.circle")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Complete \(quest.title)")
    }
}

private struct WidgetPortrait: View {
    let appearance: Appearance

    var body: some View {
        Canvas { context, size in
            let unit = min(size.width / 10, size.height / 11)
            let left = (size.width - 10 * unit) / 2
            let hair: Color = appearance.hair == "gold" ? .orange : appearance.hair == "red" ? .red : .brown
            let skin: Color = appearance.skin == "umber" ? .brown : appearance.skin == "paper" ? .yellow.opacity(0.5) : .orange
            let outfit: Color = appearance.clothes == "blue" ? .blue : appearance.clothes == "purple" ? .purple : .green
            func pixel(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
                let bounds = CGRect(x: left + x * unit, y: y * unit, width: w * unit, height: h * unit)
                context.fill(Path(bounds), with: .color(color))
            }
            pixel(2, 1, 6, 5, skin)
            pixel(2, 0, 6, 2, hair)
            pixel(2, 2, 1, 2, hair)
            if appearance.hairstyle == "Long" { pixel(7, 2, 1, 4, hair) }
            pixel(4, 3, 1, 1, .black)
            pixel(6, 3, 1, 1, .black)
            pixel(1, 7, 8, 3, outfit)
            pixel(3, 10, 2, 1, .primary)
            pixel(6, 10, 2, 1, .primary)
        }
        .accessibilityHidden(true)
    }
}
