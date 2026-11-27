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
                Label("SoloQuest focus", systemImage: "timer")
                Spacer()
                countdown(context.state.deadline)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Focus", systemImage: "timer") }
                DynamicIslandExpandedRegion(.trailing) { countdown(context.state.deadline) }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                countdown(context.state.deadline).frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "timer").accessibilityLabel("SoloQuest focus")
            }
        }
    }

    @ViewBuilder
    private func countdown(_ deadline: Date) -> some View {
        if deadline > .now {
            Text(timerInterval: Date.now...deadline, countsDown: true).monospacedDigit()
        } else {
            Text("0:00").monospacedDigit()
        }
    }
}

@main
struct SoloQuestWidgets: WidgetBundle {
    var body: some Widget {
        WinsWidget()
        FocusWidget()
    }
}
