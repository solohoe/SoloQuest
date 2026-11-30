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
        // Extra entries every 15 minutes change the character's pose without reloading data, so it feels alive.
        var entries = [entry]
        if entry.data != nil {
            let quarter = 900.0
            var moment = (entry.date.timeIntervalSinceReferenceDate / quarter).rounded(.down) * quarter + quarter
            while moment < next.timeIntervalSinceReferenceDate && entries.count < 16 {
                entries.append(QuestEntry(date: Date(timeIntervalSinceReferenceDate: moment), data: entry.data))
                moment += quarter
            }
        }
        let refresh = min(next, (entries.last?.date ?? entry.date).addingTimeInterval(900))
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }

    private func current() -> QuestEntry {
        let now = Date.now
        let profile = try? ProfileStore.shared().read()
        return QuestEntry(date: now, data: profile.map { WidgetQuestData(profile: $0, at: now) })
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
        SoloQuestWidgetView(data: entry.data, variant: variant, family: family, date: entry.date)
    }
}
