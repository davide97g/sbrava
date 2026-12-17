import Foundation
import ActivityKit

@MainActor
final class LiveActivityController {
    static let shared = LiveActivityController()
    private var activity: ActivityKit.Activity<RecordingAttributes>?

    func start(sport: Sport, autoDetected: Bool, state: RecordingAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end(dismiss: true)
        let attrs = RecordingAttributes(sportSymbol: sport.symbol, sportLabel: sport.label, autoDetected: autoDetected)
        activity = try? ActivityKit.Activity.request(
            attributes: attrs,
            content: .init(state: state, staleDate: Date().addingTimeInterval(120)),
            pushType: nil)
    }

    func update(_ state: RecordingAttributes.ContentState) {
        guard let activity else { return }
        Task { await activity.update(.init(state: state, staleDate: Date().addingTimeInterval(120))) }
    }

    func end(dismiss: Bool) {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: dismiss ? .immediate : .after(Date().addingTimeInterval(15 * 60))) }
    }
}
