import Foundation
import CoreLocation
import Observation
import UIKit

/// Glue between the cheap wake-up signals and the detector.
///
/// Battery strategy:
///   idle (significant-change + visits, ~free)
///     -> wake: app is (re)launched in background by iOS
///     -> watch for up to `watchWindow` at 10 m accuracy + motion classifier
///     -> candidate: start recording immediately (provisional), notify, Live Activity
///     -> nothing: back to idle
/// While the app is in the foreground and idle we also watch, so starting to run with the
/// app open is caught within the dwell time.
@MainActor
@Observable
final class AutoDetectCoordinator {
    static let shared = AutoDetectCoordinator()

    private(set) var isWatching = false
    private(set) var lastWake: (reason: String, at: Date)?

    @ObservationIgnored private var detector = ActivityDetector()
    @ObservationIgnored private var watchDeadline: Date?
    @ObservationIgnored private var recentFixes: [CLLocation] = []
    @ObservationIgnored private var watchTimer: Timer?
    @ObservationIgnored private let engine = LocationEngine.shared
    @ObservationIgnored private let session = RecordingSession.shared
    @ObservationIgnored private let settings = TrackingSettings.shared

    private let watchWindow: TimeInterval = 5 * 60

    func activate() {
        engine.onWake = { [weak self] reason in self?.handleWake(reason) }
        if session.state != .recording && session.state != .paused { engine.setMode(.idle) }
    }

    func appBecameActive() {
        guard settings.autoDetectEnabled, session.state == .idle || session.state == .finished else { return }
        beginWatching(reason: "foreground", window: .infinity)
    }

    func appEnteredBackground() {
        // Foreground watching is open-ended; in background keep only the remaining short window.
        if isWatching, watchDeadline == .distantFuture { watchDeadline = Date().addingTimeInterval(watchWindow) }
    }

    private func handleWake(_ reason: String) {
        lastWake = (reason, Date())
        guard settings.autoDetectEnabled, engine.hasAlways,
              session.state == .idle || session.state == .finished else { return }
        beginWatching(reason: reason, window: watchWindow)
    }

    private func beginWatching(reason: String, window: TimeInterval) {
        detector.config.enabledSports = settings.enabledSports
        watchDeadline = window.isFinite ? Date().addingTimeInterval(window) : .distantFuture
        guard !isWatching else { return }
        isWatching = true
        recentFixes.removeAll()
        detector.reset()

        engine.onLocation = { [weak self] in self?.ingest($0) }
        engine.onMotion = { [weak self] hint, date in self?.detector.ingest(motion: hint, at: date) }
        engine.setMode(.watch)

        // Back-fill motion history: after a background relaunch we may already be 1-2 min in.
        Task {
            for (hint, date) in await engine.recentMotion(since: Date().addingTimeInterval(-180)) {
                detector.ingest(motion: hint, at: date)
            }
        }

        watchTimer?.invalidate()
        watchTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let d = self.watchDeadline, Date() > d else { return }
                self.stopWatching()
            }
        }
    }

    func stopWatching() {
        guard isWatching else { return }
        isWatching = false
        watchTimer?.invalidate(); watchTimer = nil
        engine.onLocation = nil
        engine.onMotion = nil
        if session.state != .recording && session.state != .paused { engine.setMode(.idle) }
    }

    private func ingest(_ loc: CLLocation) {
        recentFixes.append(loc)
        recentFixes.removeAll { $0.timestamp < Date().addingTimeInterval(-300) }
        let speed = loc.speed >= 0 ? loc.speed : 0
        let sample = ActivityDetector.Sample(time: loc.timestamp, coordinate: loc.coordinate,
                                             speed: speed, accuracy: loc.horizontalAccuracy)
        guard let c = detector.ingest(sample) else { return }
        fire(c)
    }

    private func fire(_ c: ActivityDetector.Candidate) {
        let backfill = recentFixes.filter { $0.timestamp >= c.startedAt }
        stopWatching()
        session.start(sport: c.sport, autoDetected: true, backfill: backfill, startedAt: c.startedAt)
        Notifications.autoStarted(sport: c.sport, at: c.startedAt)
    }

    /// User said "no": discard and stay quiet for the cooldown.
    func userRejected() {
        session.discard()
        detector.snooze()
    }
}
