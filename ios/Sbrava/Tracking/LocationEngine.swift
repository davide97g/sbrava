import Foundation
import CoreLocation
import CoreMotion
import Observation

/// Single owner of CLLocationManager / CoreMotion. Three power modes:
///  - `.idle`:   only significant-change + visit monitoring (near-zero battery, wakes the app)
///  - `.watch`:  10 m accuracy, 10 m filter, for a few minutes after a wake to look for a sport start
///  - `.record`: best accuracy, no filter, background-capable, for an active recording
@MainActor
@Observable
final class LocationEngine: NSObject {
    enum Mode: Equatable { case idle, watch, record(Sport) }

    static let shared = LocationEngine()

    private(set) var mode: Mode = .idle
    private(set) var authorization: CLAuthorizationStatus = .notDetermined
    private(set) var lastLocation: CLLocation?
    private(set) var motionHint: ActivityDetector.MotionHint = .unknown

    /// Raw fixes, in order. Consumers filter themselves.
    @ObservationIgnored var onLocation: ((CLLocation) -> Void)?
    @ObservationIgnored var onMotion: ((ActivityDetector.MotionHint, Date) -> Void)?
    @ObservationIgnored var onRelativeAltitude: ((Double) -> Void)?
    @ObservationIgnored var onWake: ((String) -> Void)?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let motion = CMMotionActivityManager()
    @ObservationIgnored private let altimeter = CMAltimeter()
    @ObservationIgnored private var backgroundSession: CLBackgroundActivitySession?
    @ObservationIgnored private let motionQueue = OperationQueue()

    override init() {
        super.init()
        manager.delegate = self
        authorization = manager.authorizationStatus
        motionQueue.maxConcurrentOperationCount = 1
    }

    var hasAlways: Bool { authorization == .authorizedAlways }
    var canTrack: Bool { authorization == .authorizedAlways || authorization == .authorizedWhenInUse }

    func requestWhenInUse() { manager.requestWhenInUseAuthorization() }
    /// iOS only shows the Always upgrade prompt after When-In-Use has been granted.
    func requestAlways() { manager.requestAlwaysAuthorization() }

    func requestMotion() {
        guard CMMotionActivityManager.isActivityAvailable() else { return }
        // A zero-length query is the documented way to trigger the Motion permission prompt.
        motion.queryActivityStarting(from: Date(), to: Date(), to: motionQueue) { _, _ in }
    }

    // MARK: modes

    func setMode(_ new: Mode) {
        guard new != mode else { return }
        mode = new
        switch new {
        case .idle:
            manager.stopUpdatingLocation()
            stopAltimeter()
            backgroundSession?.invalidate(); backgroundSession = nil
            if hasAlways {
                manager.startMonitoringSignificantLocationChanges()
                manager.startMonitoringVisits()
            }
        case .watch:
            manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            manager.distanceFilter = 8
            manager.activityType = .fitness
            manager.pausesLocationUpdatesAutomatically = false
            manager.allowsBackgroundLocationUpdates = hasAlways
            manager.showsBackgroundLocationIndicator = false
            manager.startUpdatingLocation()
            startMotionUpdates()
        case .record(let sport):
            manager.desiredAccuracy = kCLLocationAccuracyBest
            manager.distanceFilter = kCLDistanceFilterNone
            manager.activityType = sport.clActivityType
            manager.pausesLocationUpdatesAutomatically = false   // never stop mid-activity
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
            if backgroundSession == nil { backgroundSession = CLBackgroundActivitySession() }
            manager.startUpdatingLocation()
            startMotionUpdates()
            startAltimeter()
        }
    }

    // MARK: CoreMotion

    private func startMotionUpdates() {
        guard CMMotionActivityManager.isActivityAvailable() else { return }
        motion.startActivityUpdates(to: motionQueue) { [weak self] a in
            guard let a else { return }
            let hint = Self.hint(from: a)
            let date = a.startDate
            Task { @MainActor in
                self?.motionHint = hint
                self?.onMotion?(hint, date)
            }
        }
    }

    /// Recent motion history, used right after a background wake to back-fill the detector.
    func recentMotion(since: Date) async -> [(ActivityDetector.MotionHint, Date)] {
        guard CMMotionActivityManager.isActivityAvailable() else { return [] }
        return await withCheckedContinuation { cont in
            motion.queryActivityStarting(from: since, to: Date(), to: motionQueue) { acts, _ in
                cont.resume(returning: (acts ?? []).map { (Self.hint(from: $0), $0.startDate) })
            }
        }
    }

    nonisolated static func hint(from a: CMMotionActivity) -> ActivityDetector.MotionHint {
        guard a.confidence != .low else { return .unknown }
        if a.automotive { return .automotive }
        if a.cycling { return .cycling }
        if a.running { return .running }
        if a.walking { return .walking }
        if a.stationary { return .stationary }
        return .unknown
    }

    private func startAltimeter() {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        altimeter.startRelativeAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
            guard let rel = data?.relativeAltitude.doubleValue else { return }
            Task { @MainActor in self?.onRelativeAltitude?(rel) }
        }
    }

    private func stopAltimeter() { altimeter.stopRelativeAltitudeUpdates() }
}

extension LocationEngine: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let status = m.authorizationStatus
        MainActor.assumeIsolated {
            authorization = status
            if mode == .idle, status == .authorizedAlways {
                manager.startMonitoringSignificantLocationChanges()
                manager.startMonitoringVisits()
            }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            for loc in locations {
                lastLocation = loc
                onLocation?(loc)
            }
            if mode == .idle { onWake?("significant-change") }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didVisit visit: CLVisit) {
        // A departure (departureDate set) is the best cheap "you just left" signal.
        guard visit.departureDate != .distantFuture else { return }
        MainActor.assumeIsolated { onWake?("visit-departure") }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
}
