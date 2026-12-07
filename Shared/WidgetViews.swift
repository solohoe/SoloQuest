import AppIntents
import SwiftUI
import WidgetKit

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
        case .checklist: "SoloQuest Tasks"
        case .today: "SoloQuest Today"
        }
    }

    var description: String {
        switch self {
        case .character: "Your level, progress to the next level and health."
        case .progress: "How much of today is done, with today’s study time."
        case .next: "The next daily task, ready to check off."
        case .checklist: "Today’s progress and the next tasks to check off."
        case .today: "Today’s progress, study time, next deadline and tasks to check off."
        }
    }

    var families: [WidgetFamily] {
        switch self {
        case .character: [.systemSmall, .accessoryRectangular, .accessoryCircular]
        case .progress: [.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        case .next: [.systemSmall, .systemMedium, .accessoryRectangular]
        case .checklist: [.systemMedium, .systemLarge, .accessoryRectangular]
        case .today: [.systemMedium, .systemLarge]
        }
    }
}

/// SoloQuest's green, used where widgets show in full color on the Home Screen.
private let brand = Color(red: 0.26, green: 0.57, blue: 0.32)

/// Every SoloQuest task and character widget. Lock Screen sizes stay to one idea each, so text never clips:
/// tasks show progress and what's next, the character shows level, XP and health.
struct SoloQuestWidgetView: View {
    let data: WidgetQuestData?
    let variant: QuestWidgetVariant
    let family: WidgetFamily
    /// The timeline entry's moment, which picks the character's pose.
    var date: Date = .now
    /// Forces a pose, for previews.
    var emote: WidgetEmote?

    var body: some View {
        if let data {
            switch variant {
            case .character: character(data)
            case .progress: progress(data)
            case .next: nextTask(data)
            case .checklist: checklist(data)
            case .today: today(data)
            }
        } else {
            Label("Open SoloQuest", systemImage: "checklist").font(.caption)
        }
    }

    // MARK: Character

    @ViewBuilder
    private func character(_ data: WidgetQuestData) -> some View {
        switch family {
        case .accessoryCircular:
            levelGauge(data)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                levelGauge(data).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.name).font(.headline).lineLimit(1).privacySensitive()
                    ProgressBar(value: data.levelProgress, tint: .primary)
                    Text(characterLine(data)).font(.caption2).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(data.name).font(.headline).lineLimit(1).privacySensitive()
                    Spacer(minLength: 0)
                    Image(systemName: "shield.lefthalf.filled").foregroundStyle(brand)
                }
                Spacer(minLength: 0)
                Text("Level").font(.caption).foregroundStyle(.secondary)
                Text("\(data.level)").font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                ProgressBar(value: data.levelProgress, tint: brand)
                Text(data.xpToNextLevel.map { "\($0.formatted()) XP to level \(data.level + 1)" } ?? "Highest level")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                if let health = data.health {
                    Label("\(health) HP", systemImage: "heart.fill").font(.caption2.weight(.semibold))
                        .foregroundStyle(health < 40 ? .red : .secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func levelGauge(_ data: WidgetQuestData) -> some View {
        Gauge(value: data.levelProgress) {
            Text("LV")
        } currentValueLabel: {
            Text("\(data.level)").font(.system(.title3, design: .rounded).weight(.bold))
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel("Level \(data.level)")
        .accessibilityValue("\(Int(data.levelProgress * 100)) percent to the next level")
    }

    private func characterLine(_ data: WidgetQuestData) -> String {
        let xp = data.xpToNextLevel.map { "\($0.formatted()) XP to go" } ?? "Highest level"
        return data.health.map { "\($0) HP · " + xp } ?? xp
    }

    // MARK: Progress

    @ViewBuilder
    private func progress(_ data: WidgetQuestData) -> some View {
        switch family {
        case .accessoryInline:
            Label(data.quests.isEmpty ? "No tasks today" : "\(data.completed)/\(data.quests.count) tasks · \(data.studyText) studied",
                  systemImage: data.open.isEmpty && !data.quests.isEmpty ? "checkmark.circle.fill" : "checklist")
        case .accessoryCircular:
            taskGauge(data)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                taskGauge(data).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 1) {
                    Text(data.open.isEmpty ? (data.quests.isEmpty ? "No tasks today" : "All done") : "\(data.open.count) left today")
                        .font(.headline).lineLimit(1)
                    Label(data.studyText + " studied", systemImage: "timer").font(.caption2)
                    if let deadline = data.nextDeadline {
                        Text(deadline).font(.caption2).lineLimit(1).privacySensitive()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 8) {
                Text("Today").font(.headline)
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 10)
                    Circle().trim(from: 0, to: max(0.001, data.fraction))
                        .stroke(brand, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(data.quests.isEmpty ? "–" : "\(data.completed)/\(data.quests.count)")
                            .font(.system(.title2, design: .rounded).weight(.bold)).monospacedDigit()
                        Text("tasks").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                Label(data.studyText, systemImage: "timer").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }

    private func taskGauge(_ data: WidgetQuestData) -> some View {
        Gauge(value: data.fraction) {
            Image(systemName: "checkmark")
        } currentValueLabel: {
            Text(data.quests.isEmpty ? "–" : "\(data.completed)/\(data.quests.count)")
                .font(.system(.body, design: .rounded).weight(.bold))
                .minimumScaleFactor(0.6)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel("Tasks")
        .accessibilityValue("\(data.completed) of \(data.quests.count) complete")
    }

    // MARK: Next task

    @ViewBuilder
    private func nextTask(_ data: WidgetQuestData) -> some View {
        if let task = data.next {
            HStack(alignment: family == .accessoryRectangular ? .center : .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    Text(task.title).font(.headline).lineLimit(2).privacySensitive()
                    if !task.skills.isEmpty { Text(task.skills).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                if task.actionable { checkButton(task, day: data.day, size: family == .accessoryRectangular ? .title2 : .title) }
            }
            .frame(maxWidth: .infinity, maxHeight: family == .accessoryRectangular ? nil : .infinity, alignment: .topLeading)
        } else {
            Label(data.quests.isEmpty ? "No tasks today" : "All done today", systemImage: "checkmark.circle")
                .font(.headline)
        }
    }

    // MARK: Checklist

    @ViewBuilder
    private func checklist(_ data: WidgetQuestData) -> some View {
        let pose = emote ?? WidgetEmote.choose(for: data, at: date)
        if family == .accessoryRectangular {
            // Your top tasks in the order you set on Home, with your character alive and reacting to the day on the right.
            // With three or more left, the title gives way so the top three fit.
            let top = data.open.prefix(3)
            let compact = top.count == 3
            HStack(alignment: .center, spacing: 4) {
                VStack(alignment: .leading, spacing: compact ? 1 : 2) {
                    if !compact {
                        Text(leftTitle(data)).font(.headline).lineLimit(1)
                    }
                    if data.open.isEmpty {
                        Label(data.studyText + " studied", systemImage: "timer").font(.caption2)
                    }
                    ForEach(top) { task in
                        HStack(spacing: 5) {
                            if task.actionable {
                                checkButton(task, day: data.day, size: compact ? .callout : .body)
                            } else {
                                Image(systemName: "circle.dotted").font(compact ? .callout : .body)
                                    .accessibilityLabel("Open in SoloQuest")
                            }
                            Text(task.title).font(.caption.weight(.semibold)).lineLimit(1).privacySensitive()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                WidgetCharacterFigure(appearance: data.appearance, emote: pose)
                    .frame(width: 58, height: 76)
                    .accessibilityElement()
                    .accessibilityLabel("\(data.name) is \(pose.caption)")
            }
        } else {
            // A full-width Home Screen block: tasks left on the left, your character in a colored scene on the right.
            let large = family == .systemLarge
            let limit = large ? 7 : 3
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: large ? 10 : 7) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(leftTitle(data)).font(.title3.weight(.bold)).lineLimit(1)
                        Text(data.quests.isEmpty ? "Nothing scheduled" : "\(data.completed) of \(data.quests.count) done · \(data.studyText) studied")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        ProgressBar(value: data.fraction, tint: brand).padding(.top, 2)
                    }
                    if data.open.isEmpty && !data.quests.isEmpty {
                        Label("Every task is done", systemImage: "checkmark.seal.fill").font(.subheadline).foregroundStyle(brand)
                    }
                    ForEach(data.open.prefix(limit)) { task in taskRow(task, day: data.day) }
                    if data.open.count > limit {
                        Text("+\(data.open.count - limit) more").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                CharacterScene(data: data, emote: pose, date: date, showLevel: large)
                    .frame(width: large ? 132 : 112)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private func leftTitle(_ data: WidgetQuestData) -> String {
        data.open.isEmpty ? (data.quests.isEmpty ? "No tasks today" : "All done!") : "\(data.open.count) left today"
    }

    // MARK: Today

    private func today(_ data: WidgetQuestData) -> some View {
        let limit = family == .systemLarge ? 7 : 3
        return VStack(alignment: .leading, spacing: 8) {
            header(data)
            HStack(spacing: 12) {
                Label(data.studyText, systemImage: "timer")
                if let deadline = data.nextDeadline {
                    Label(deadline, systemImage: "flag").lineLimit(1).privacySensitive()
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            if data.open.isEmpty {
                Label(data.quests.isEmpty ? "No tasks today" : "All done today", systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(brand)
            }
            ForEach(data.open.prefix(limit)) { task in taskRow(task, day: data.day) }
            if data.open.count > limit {
                Text("+\(data.open.count - limit) more").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Shared pieces

    /// “Today” with the done count and a thin progress bar.
    private func header(_ data: WidgetQuestData) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today").font(.headline)
                Spacer()
                Text(data.quests.isEmpty ? "–" : "\(data.completed) of \(data.quests.count)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressBar(value: data.fraction, tint: brand)
        }
    }

    private func taskRow(_ task: WidgetQuest, day: QuestDay) -> some View {
        HStack(spacing: 8) {
            if task.actionable {
                checkButton(task, day: day, size: .title3)
            } else {
                Image(systemName: task.complete ? "checkmark.circle.fill" : task.skipped ? "minus.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.complete ? brand : Color.secondary)
                    .accessibilityLabel(task.complete ? "Completed" : task.skipped ? "Skipped" : "Open in SoloQuest")
            }
            Text(task.title)
                .font(.subheadline)
                .strikethrough(task.complete)
                .foregroundStyle(task.complete || task.skipped ? Color.secondary : Color.primary)
                .lineLimit(1)
                .privacySensitive()
        }
    }

    private func checkButton(_ task: WidgetQuest, day: QuestDay, size: Font) -> some View {
        Button(intent: CompleteWidgetQuest(questID: task.id, day: day)) {
            Image(systemName: "circle").font(size).foregroundStyle(family.isAccessory ? Color.primary : brand)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Complete \(task.title)")
    }
}

/// Your character in full color, standing in a small scene whose sky follows the time of day.
private struct CharacterScene: View {
    let data: WidgetQuestData
    let emote: WidgetEmote
    let date: Date
    let showLevel: Bool

    private enum Sky { case morning, day, evening, night }

    private var sky: Sky {
        switch QuestDay.calendar.component(.hour, from: date) {
        case 6..<11: .morning
        case 11..<17: .day
        case 17..<20: .evening
        default: .night
        }
    }

    private var colors: [Color] {
        switch sky {
        case .morning: [Color(red: 1.0, green: 0.80, blue: 0.56), Color(red: 0.74, green: 0.87, blue: 0.96)]
        case .day: [Color(red: 0.45, green: 0.70, blue: 0.95), Color(red: 0.78, green: 0.90, blue: 0.99)]
        case .evening: [Color(red: 0.98, green: 0.58, blue: 0.40), Color(red: 0.52, green: 0.40, blue: 0.72)]
        case .night: [Color(red: 0.08, green: 0.10, blue: 0.27), Color(red: 0.22, green: 0.19, blue: 0.45)]
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            GeometryReader { proxy in
                let size = proxy.size
                // Sun or moon, and stars at night.
                Circle()
                    .fill(sky == .night ? Color(white: 0.95) : Color(red: 1.0, green: 0.92, blue: 0.55))
                    .frame(width: 18, height: 18)
                    .position(x: 20, y: showLevel ? 42 : 20)
                if sky == .night {
                    ForEach(0..<7, id: \.self) { index in
                        Circle().fill(Color.white.opacity(0.85))
                            .frame(width: index.isMultiple(of: 3) ? 3 : 2)
                            .position(x: size.width * [0.12, 0.3, 0.5, 0.22, 0.62, 0.4, 0.8][index],
                                      y: size.height * [0.1, 0.22, 0.08, 0.38, 0.3, 0.45, 0.42][index])
                    }
                }
                // Rolling ground.
                Ellipse()
                    .fill(sky == .night ? Color(red: 0.16, green: 0.30, blue: 0.20) : Color(red: 0.42, green: 0.63, blue: 0.34))
                    .frame(width: size.width * 1.6, height: size.height * 0.34)
                    .position(x: size.width / 2, y: size.height * 0.98)
            }
            // Keep the figure's proportions, so a tall scene doesn't make it too wide to fit.
            WidgetCharacterFigure(appearance: data.appearance, emote: emote, monochrome: false)
                .aspectRatio(100.0 / 132.0, contentMode: .fit)
                .padding(.horizontal, 6)
                .padding(.top, showLevel ? 30 : 16)
                .padding(.bottom, 4)
            if showLevel {
                VStack {
                    Text("\(data.name) · Lv \(data.level)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(sky == .night || sky == .evening ? Color.white : Color.black.opacity(0.75))
                        .lineLimit(1)
                        .privacySensitive()
                        .padding(.top, 8)
                    Spacer()
                }
            }
        }
        .clipShape(.rect(cornerRadius: 14))
        .accessibilityElement()
        .accessibilityLabel("\(data.name), level \(data.level), is \(emote.caption)")
    }
}

/// A thin rounded bar. Drawn with shapes so it looks the same in widgets, Lock Screen tinting and previews.
private struct ProgressBar: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.25))
                Capsule().fill(tint).frame(width: max(4, proxy.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

private extension WidgetFamily {
    var isAccessory: Bool { self == .accessoryCircular || self == .accessoryRectangular || self == .accessoryInline }
}
