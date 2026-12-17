import Foundation
import CoreLocation
import Observation
import SwiftData
import UIKit

/// The in-progress activity. Owns filtering, stats, auto-stop and crash journaling.
///
/// Stopping rules (as requested):
///  - Standing still NEVER pauses or ends the recording; samples keep coming.
///  - Moving time excludes still periods (auto-pause for stats only).
///  - After `stationaryTimeout` (default 15 min, configurable) of continuous stillness the
///    activity is closed automatically and trimmed back to the last moment of movement.
///  - Otherwise the user stops it by hand.
@MainActor
@Observable
final class RecordingSession {
    enum State: Equatable { case idle, recording, paused, finished }

    static let shared = RecordingSession()

    private(set) var state: State = .idle
    private(set) var sport: Sport = .run
    private(set) var autoDetected = false
    private(set) var isProvisional = false
    private(set) var startDate: Date?
    private(set) var points: [TrackPoint] = []
    private(set) var distance: Double = 0
    private(set) var movingTime: TimeInterval = 0
    private(set) var elevationGain: Double = 0
    private(set) var currentSpeed: Double = 0
    private(set) var maxSpeed: Double = 0
    private(set) var isMoving = false
    private(set) var stillSince: Date?
    private(set) var gpsAccuracy: Double?
    private(set) var splits: [Split] = []
    /// The route as drawn: Douglas-Peucker'd, refreshed incrementally.
    private(set) var drawnRoute: [CLLocationCoordinate2D] = []
    private(set) var now = Date()

    @ObservationIgnored var onFinish: ((Activity) -> Void)?
    @ObservationIgnored var modelContext: ModelContext?

    @ObservationIgnored private var filter = GPSFilter(sport: .run)
    @ObservationIgnored private var lastAcceptedForStats: TrackPoint?
    @ObservationIgnored private var lastMovingAt: Date?
    @ObservationIgnored private var pausedAt: Date?
    @ObservationIgnored private var pausedTotal: TimeInterval = 0
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var baroBase: Double?
    @ObservationIgnored private var lastBaro: Double?
    @ObservationIgnored private var elevAnchor: Double?
    @ObservationIgnored private var splitStart = (distance: 0.0, moving: 0.0, alt: 0.0)
    @ObservationIgnored private var journal = RecordingJournal()
    @ObservationIgnored private var lastJournalWrite = Date.distantPast
    @ObservationIgnored private let engine = LocationEngine.shared
    @ObservationIgnored private let settings = TrackingSettings.shared

    var elapsed: TimeInterval {
        guard let startDate else { return 0 }
        let end = state == .paused ? (pausedAt ?? now) : now
        return max(0, end.timeIntervalSince(startDate) - pausedTotal)
    }

    var averagePace: TimeInterval { distance > 20 ? movingTime / (distance / 1000) : 0 }

    var stillFor: TimeInterval { stillSince.map { now.timeIntervalSince($0) } ?? 0 }
    var autoStopIn: TimeInterval? {
        guard stillSince != nil else { return nil }
        return max(0, settings.stationaryTimeout - stillFor)
    }

    // MARK: lifecycle

    func start(sport: Sport, autoDetected: Bool = false, backfill: [CLLocation] = [], startedAt: Date = Date()) {
        guard state == .idle || state == .finished else { return }
        resetStats()
        self.sport = sport
        self.autoDetected = autoDetected
        self.isProvisional = autoDetected
        self.startDate = startedAt
        filter = GPSFilter(sport: sport)
        filter.sessionStart = startedAt
        state = .recording
        lastMovingAt = Date()

        engine.onLocation = { [weak self] in self?.ingest($0) }
        engine.onRelativeAltitude = { [weak self] in self?.ingestBarometer($0) }
        engine.setMode(.record(sport))

        // Auto-detected: replay the fixes that triggered detection so the first metres aren't lost.
        for loc in backfill { ingest(loc, live: false) }

        startTicker()
        LiveActivityController.shared.start(sport: sport, autoDetected: autoDetected, state: liveState())
        HeartRateMonitor.shared.connectPaired()
        VoiceCoach.shared.announceStart(sport: sport, auto: autoDetected)
        Haptics.success()
    }

    func confirm() {
        isProvisional = false
        LiveActivityController.shared.update(liveState())
    }

    func discard() {
        teardown()
        journal.clear()
        LiveActivityController.shared.end(dismiss: true)
        state = .idle
        resetStats()
    }

    func pause() {
        guard state == .recording else { return }
        state = .paused
        pausedAt = Date()
        LiveActivityController.shared.update(liveState())
        VoiceCoach.shared.announcePause()
        Haptics.tap()
    }

    func resume() {
        guard state == .paused, let pausedAt else { return }
        pausedTotal += Date().timeIntervalSince(pausedAt)
        self.pausedAt = nil
        state = .recording
        stillSince = nil
        lastMovingAt = Date()
        filter.reset()  // don't connect a straight line across the pause
        LiveActivityController.shared.update(liveState())
        VoiceCoach.shared.announceResume()
        Haptics.tap()
    }

    /// Ends and saves. `trimTo` cuts the trailing still period (used by auto-stop).
    @discardableResult
    func finish(trimTo: Date? = nil) -> Activity? {
        guard state == .recording || state == .paused, let startDate else { return nil }
        if state == .paused { resume() }
        var track = points
        let end = trimTo ?? Date()
        if let trimTo { track.removeAll { $0.date > trimTo } }
        teardown()

        closeSplit(final: true)
        let activity = Activity(
            sport: sport,
            title: Activity.defaultTitle(for: sport, at: startDate),
            startDate: startDate, endDate: end,
            distance: distance, movingTime: movingTime,
            elapsedTime: end.timeIntervalSince(startDate) - pausedTotal,
            elevationGain: elevationGain, maxSpeed: maxSpeed,
            autoDetected: autoDetected, track: track, splits: splits)

        if distance >= 50 || track.count >= 10 {
            modelContext?.insert(activity)
            try? modelContext?.save()
            Task { await HealthExporter.shared.export(activity) }
            MatchingService.shared.enqueue(activity, context: modelContext)
        }
        journal.clear()
        state = .finished
        LiveActivityController.shared.end(dismiss: false)
        Haptics.success()
        onFinish?(activity)
        return activity
    }

    func reset() { state = .idle; resetStats() }

    // MARK: ingest

    private func ingest(_ loc: CLLocation, live: Bool = true) {
        guard state == .recording else { return }
        gpsAccuracy = loc.horizontalAccuracy
        guard let out = filter.process(loc) else { return }

        let alt = elevation(gps: out.altitude)
        let pt = TrackPoint(lat: out.coordinate.latitude, lon: out.coordinate.longitude, alt: alt,
                            t: out.timestamp.timeIntervalSinceReferenceDate,
                            speed: out.speed, hAcc: out.accuracy,
                            hr: HeartRateMonitor.shared.currentBPM)

        // Moving / still with hysteresis so a GPS shimmer at a traffic light doesn't count.
        let movingNow = out.speed > (isMoving ? sport.stoppedSpeed : sport.stoppedSpeed * 1.6)
        if movingNow {
            isMoving = true
            stillSince = nil
            lastMovingAt = out.timestamp
        } else if isMoving || stillSince == nil {
            isMoving = false
            stillSince = stillSince ?? out.timestamp
        }

        if let prev = lastAcceptedForStats {
            let d = Geo.distance(prev.coordinate, pt.coordinate)
            let dt = pt.t - prev.t
            // Only count distance while moving; drift while still is the #1 cause of fake km.
            if isMoving, d < sport.maxSpeed * max(dt, 1) {
                distance += d
                movingTime += dt
            }
        }
        lastAcceptedForStats = pt
        currentSpeed = isMoving ? out.speed : 0
        maxSpeed = max(maxSpeed, currentSpeed)
        points.append(pt)

        if distance - splitStart.distance >= 1000 { closeSplit(final: false) }
        if points.count % 5 == 0 || points.count < 5 { refreshDrawnRoute() }
        if Date().timeIntervalSince(lastJournalWrite) > 15 { writeJournal() }
    }

    private func ingestBarometer(_ relative: Double) {
        lastBaro = relative
    }

    /// Barometer gives clean *relative* altitude; anchor it to GPS altitude once.
    /// Gain is accumulated with a 3 m dead-band to ignore pressure noise.
    private func elevation(gps: Double) -> Double {
        let alt: Double
        if let lastBaro {
            if baroBase == nil { baroBase = gps - lastBaro }
            alt = (baroBase ?? 0) + lastBaro
        } else {
            alt = gps
        }
        if let a = elevAnchor {
            if alt - a >= 3 { elevationGain += alt - a; elevAnchor = alt }
            else if a - alt >= 3 { elevAnchor = alt }
        } else {
            elevAnchor = alt
        }
        return alt
    }

    private func closeSplit(final: Bool) {
        let d = distance - splitStart.distance
        guard d > (final ? 50 : 0) else { return }
        let alt = points.last?.alt ?? 0
        splits.append(Split(index: splits.count + 1, distance: d,
                            movingTime: movingTime - splitStart.moving,
                            elevationDelta: alt - splitStart.alt))
        splitStart = (distance, movingTime, alt)
        if !final {
            if settings.hapticsEnabled { Haptics.split() }
            VoiceCoach.shared.announceSplit(splits[splits.count - 1], sport: sport, totalDistance: distance,
                                            elapsed: elapsed, heartRate: HeartRateMonitor.shared.currentBPM)
        }
    }

    private func refreshDrawnRoute() {
        drawnRoute = Geo.simplify(points.map(\.coordinate), tolerance: 1.5)
    }

    // MARK: ticking, auto-stop

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private var lastLiveUpdate = Date.distantPast
    private func tick() {
        now = Date()
        guard state == .recording else { return }

        // No fixes at all for a while (indoors, tunnel) also counts as still.
        if let last = points.last, now.timeIntervalSince(last.date) > 30, stillSince == nil {
            stillSince = last.date
            isMoving = false
            currentSpeed = 0
        }

        if let left = autoStopIn, left <= 120, left > 119 {
            VoiceCoach.shared.announceAutoStopSoon(minutesLeft: 2)
        }

        if let stillSince, now.timeIntervalSince(stillSince) >= settings.stationaryTimeout {
            let trimmedEnd = lastMovingAt ?? stillSince
            if let activity = finish(trimTo: trimmedEnd) {
                Notifications.autoStopped(activity: activity, afterMinutes: settings.stationaryTimeoutMinutes)
            }
            return
        }

        if now.timeIntervalSince(lastLiveUpdate) >= 5 {
            lastLiveUpdate = now
            LiveActivityController.shared.update(liveState())
        }
    }

    func liveState() -> RecordingAttributes.ContentState {
        .init(distance: distance,
              timerStart: Date().addingTimeInterval(-elapsed),
              paceSecondsPerKm: currentSpeed > 0.3 ? 1000 / currentSpeed : 0,
              isPaused: state == .paused,
              isProvisional: isProvisional,
              stoppedForMinutes: Int(stillFor / 60))
    }

    // MARK: persistence

    private func writeJournal() {
        lastJournalWrite = Date()
        guard let startDate else { return }
        journal.write(.init(sport: sport, startDate: startDate, autoDetected: autoDetected,
                            pausedTotal: pausedTotal, points: points, distance: distance,
                            movingTime: movingTime, elevationGain: elevationGain, splits: splits))
    }

    /// Called at launch: an interrupted recording is resumed if recent, otherwise saved.
    func recoverIfNeeded() {
        guard state == .idle, let snap = journal.read() else { return }
        let lastT = snap.points.last?.date ?? snap.startDate
        resetStats()
        sport = snap.sport
        startDate = snap.startDate
        autoDetected = snap.autoDetected
        pausedTotal = snap.pausedTotal
        points = snap.points
        distance = snap.distance
        movingTime = snap.movingTime
        elevationGain = snap.elevationGain
        splits = snap.splits
        lastAcceptedForStats = points.last
        splitStart = (splits.reduce(0) { $0 + $1.distance }, splits.reduce(0) { $0 + $1.movingTime }, points.last?.alt ?? 0)
        refreshDrawnRoute()
        state = .recording

        if Date().timeIntervalSince(lastT) < settings.stationaryTimeout {
            filter = GPSFilter(sport: sport)
            lastMovingAt = lastT
            stillSince = lastT
            engine.onLocation = { [weak self] in self?.ingest($0) }
            engine.onRelativeAltitude = { [weak self] in self?.ingestBarometer($0) }
            engine.setMode(.record(sport))
            startTicker()
            LiveActivityController.shared.start(sport: sport, autoDetected: autoDetected, state: liveState())
        } else {
            finish(trimTo: lastT)
        }
    }

    private func teardown() {
        ticker?.invalidate(); ticker = nil
        engine.onLocation = nil
        engine.onRelativeAltitude = nil
        engine.setMode(.idle)
        HeartRateMonitor.shared.disconnect()
    }

    private func resetStats() {
        points = []; drawnRoute = []; splits = []
        distance = 0; movingTime = 0; elevationGain = 0; currentSpeed = 0; maxSpeed = 0
        isMoving = false; stillSince = nil; gpsAccuracy = nil; startDate = nil
        isProvisional = false; autoDetected = false
        lastAcceptedForStats = nil; lastMovingAt = nil; pausedAt = nil; pausedTotal = 0
        baroBase = nil; lastBaro = nil; elevAnchor = nil
        splitStart = (0, 0, 0)
    }
}

/// Crash/kill safety: the in-progress track is snapshotted to disk every ~15 s.
struct RecordingJournal {
    struct Snapshot: Codable {
        var sport: Sport
        var startDate: Date
        var autoDetected: Bool
        var pausedTotal: TimeInterval
        var points: [TrackPoint]
        var distance: Double
        var movingTime: TimeInterval
        var elevationGain: Double
        var splits: [Split]
    }

    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("recording-journal.plist")
    }

    func write(_ s: Snapshot) {
        let enc = PropertyListEncoder(); enc.outputFormat = .binary
        guard let data = try? enc.encode(s) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func read() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(Snapshot.self, from: data)
    }

    func clear() { try? FileManager.default.removeItem(at: url) }
}

enum Haptics {
    static func tap() { guard TrackingSettings.shared.hapticsEnabled else { return }; UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { guard TrackingSettings.shared.hapticsEnabled else { return }; UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func split() { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1) }
}
