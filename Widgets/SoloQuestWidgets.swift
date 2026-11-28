import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private struct WinEntry: TimelineEntry {
    let date: Date
    let count: Int?
}

private struct WinProvider: TimelineProvider {
    func placeholder(in context: Context) -> WinEntry { WinEntry(date: .now, count: 0) }

    func getSnapshot(in context: Context, completion: @escaping (WinEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WinEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .after(.now.addingTimeInterval(900))))
    }

    private func current() -> WinEntry {
        WinEntry(date: .now, count: (try? ProfileStore.shared().read())?.smallWins)
    }
}

private struct WinsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoloQuestWins", provider: WinProvider()) { entry in
            VStack(alignment: .leading) {
                Label("Small wins", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                if let count = entry.count {
                    HStack {
                        Text(count, format: .number).font(.title2.monospacedDigit())
                        Button(intent: RecordSmallWin()) { Image(systemName: "plus.circle") }
                            .accessibilityLabel("Record a small win")
                    }
                } else {
                    Text("Shared data unavailable").font(.caption)
                }
            }
            .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("SoloQuest Small Wins")
        .description("See and record your small wins.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

private struct FocusWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(context.state.heading ?? "SoloQuest focus").font(.headline)
                    if let details = context.state.details, !details.isEmpty {
                        Text(details).font(.caption).lineLimit(1).privacySensitive()
                    }
                    if context.state.waiting == true { Text("Open SoloQuest to continue").font(.caption) }
                    else if context.state.paused == true { Text("Paused").font(.caption) }
                }
                Spacer()
                clock(context.state).font(.title2)
                action(context)
            }
            .padding()
            .widgetURL(URL(string: "soloquest://study"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.heading ?? "Focus", systemImage: "timer").lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) { clock(context.state) }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        if let details = context.state.details, !details.isEmpty {
                            Text(details).lineLimit(1).privacySensitive()
                        }
                        if context.state.waiting == true { Text("Open SoloQuest to continue") }
                        Spacer()
                        action(context)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.paused == true ? "pause.fill" : "timer")
            } compactTrailing: {
                clock(context.state).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer").accessibilityLabel("SoloQuest focus")
            }
            .widgetURL(URL(string: "soloquest://study"))
        }
    }

    @ViewBuilder
    private func clock(_ state: FocusAttributes.ContentState) -> some View {
        Group {
            if let origin = state.stopwatchOrigin {
                Text(origin, style: .timer)
            } else if let deadline = state.deadline, deadline > .now {
                Text(timerInterval: Date.now...deadline, countsDown: true)
            } else {
                let seconds = state.frozenSeconds ?? 0
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
            }
        }
        .monospacedDigit()
    }

    @ViewBuilder
    private func action(_ context: ActivityViewContext<FocusAttributes>) -> some View {
        if let id = context.attributes.timerID, context.state.waiting != true, !context.isStale {
            let paused = context.state.paused == true
            Button(intent: ControlStudyActivity(timerID: id, resume: paused)) {
                Image(systemName: paused ? "play.fill" : "pause.fill")
            }
            .accessibilityLabel(paused ? "Resume timer" : "Pause timer")
        }
    }
}

@main
struct SoloQuestWidgets: WidgetBundle {
    var body: some Widget {
        DailyQuestWidget<CharacterWidgetDefinition>()
        DailyQuestWidget<ProgressWidgetDefinition>()
        DailyQuestWidget<NextQuestWidgetDefinition>()
        DailyQuestWidget<ChecklistWidgetDefinition>()
        DailyQuestWidget<TodayWidgetDefinition>()
        WinsWidget()
        FocusWidget()
        FocusControl()
    }
}
