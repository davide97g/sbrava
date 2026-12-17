import Foundation
import ActivityKit

/// Shared between app and widget extension: Live Activity / Dynamic Island payload.
struct RecordingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var distance: Double          // metres
        var timerStart: Date          // now - elapsed, so the widget can run its own timer
        var paceSecondsPerKm: Double  // 0 when unknown
        var isPaused: Bool
        var isProvisional: Bool       // auto-detected, waiting for the user's confirmation
        var stoppedForMinutes: Int    // > 0 when standing still: shows the auto-stop countdown
    }

    var sportSymbol: String
    var sportLabel: String
    var autoDetected: Bool
}
