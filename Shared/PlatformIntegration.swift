import ActivityKit
import AppIntents
import Foundation
import WidgetKit

struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var deadline: Date
    }
}

struct RecordSmallWin: AppIntent {
    static let title: LocalizedStringResource = "Record a Small Win"
    static let description = IntentDescription("Add one to your SoloQuest small wins tally.")

    func perform() async throws -> some IntentResult {
        _ = try ProfileStore.shared().recordWin()
        WidgetCenter.shared.reloadTimelines(ofKind: "SoloQuestWins")
        return .result()
    }
}
