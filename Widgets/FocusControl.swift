import AppIntents
import SwiftUI
import WidgetKit

/// A Control Center and Lock Screen control that starts a 25-minute focus session or pauses and resumes it.
struct FocusControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SoloQuestFocusControl") {
            ControlWidgetButton(action: ToggleFocus()) {
                Label("Focus", systemImage: "timer")
            }
        }
        .displayName("Start or Pause Focus")
        .description("Starts a 25-minute focus session, or pauses and resumes the current one.")
    }
}
