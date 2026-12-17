import Foundation
import CoreLocation

/// Decides, from a short rolling window, whether the user just *started* a sport.
///
/// Signal = a speed change: from roughly still to a sustained speed inside a sport band,
/// corroborated by CoreMotion's activity classifier when available, with a hard veto on
/// anything that looks like a vehicle (automotive classification or speeds no human does).
/// Pure value type: no CoreLocation/CoreMotion calls, so it is unit-tested directly.
struct ActivityDetector {
    struct Sample {
        let time: Date
        let coordinate: CLLocationCoordinate2D
        let speed: Double       // m/s, from GPS (Doppler) or derived
        let accuracy: Double
    }

    enum MotionHint: Equatable { case stationary, walking, running, cycling, automotive, unknown }

    struct Candidate: Equatable {
        let sport: Sport
        let startedAt: Date        // first sample of the sustained-motion run
        let distance: Double       // metres covered in the window
    }

    struct Config {
        var enabledSports: Set<Sport> = [.run, .ride]
        /// How long motion must be sustained before we fire.
        var dwell: [Sport: TimeInterval] = [.run: 45, .ride: 60, .walk: 240, .hike: 240]
        var minDistance: [Sport: Double] = [.run: 120, .ride: 250, .walk: 300, .hike: 300]
        /// Speeds above this at any point in the window veto (car, train, scooter).
        var vehicleSpeed: Double = 17
        /// If CoreMotion said automotive within this interval, veto.
        var automotiveMemory: TimeInterval = 180
        /// After a dismissed prompt or a finished activity, stay quiet this long.
        var cooldown: TimeInterval = 20 * 60
    }

    var config = Config()
    private(set) var samples: [Sample] = []
    private var lastAutomotive: Date?
    private var motion: MotionHint = .unknown
    private var motionSince: Date?
    private var quietUntil: Date?

    mutating func reset() { samples.removeAll(); motion = .unknown; motionSince = nil }

    mutating func snooze(until date: Date) { quietUntil = date; samples.removeAll() }
    mutating func snooze(from now: Date = Date()) { snooze(until: now.addingTimeInterval(config.cooldown)) }

    mutating func ingest(motion hint: MotionHint, at time: Date) {
        if hint == .automotive { lastAutomotive = time }
        if hint != motion { motion = hint; motionSince = time }
    }

    /// Feed one location; returns a candidate the first time the rules are satisfied.
    mutating func ingest(_ s: Sample) -> Candidate? {
        guard s.accuracy >= 0, s.accuracy <= 40 else { return nil }
        samples.append(s)
        let horizon = s.time.addingTimeInterval(-300)
        samples.removeAll { $0.time < horizon }

        if let quietUntil, s.time < quietUntil { return nil }
        if let lastAutomotive, s.time.timeIntervalSince(lastAutomotive) < config.automotiveMemory { return nil }
        if samples.contains(where: { $0.speed > config.vehicleSpeed }) { return nil }

        // Classify the current movement by the most recent 20 s median speed + motion hint.
        let recent = samples.filter { $0.time >= s.time.addingTimeInterval(-20) }
        guard recent.count >= 3 else { return nil }
        let v = median(recent.map(\.speed))
        guard let sport = classify(speed: v), config.enabledSports.contains(sport) else { return nil }

        // Walk backwards to find where the sustained in-band run started.
        let band = sport.speedBand
        var start = s.time
        var outOfBand: TimeInterval = 0
        for (a, b) in zip(samples.indices.reversed().dropFirst(), samples.indices.reversed()) {
            let sa = samples[a], sb = samples[b]
            if band.contains(sa.speed) || sa.speed >= band.lowerBound * 0.7 {
                start = sa.time; outOfBand = 0
            } else {
                outOfBand += sb.time.timeIntervalSince(sa.time)
                if outOfBand > 10 { break }  // tolerate a crossing / traffic light blip
            }
        }

        let dwell = s.time.timeIntervalSince(start)
        guard dwell >= config.dwell[sport] ?? 60 else { return nil }

        let run = samples.filter { $0.time >= start }
        let dist = zip(run, run.dropFirst()).reduce(0) { $0 + Geo.distance($1.0.coordinate, $1.1.coordinate) }
        guard dist >= config.minDistance[sport] ?? 150 else { return nil }

        // Straight-line sanity: average speed over the window must agree with the band too.
        let avg = dist / max(dwell, 1)
        guard avg >= band.lowerBound * 0.8, avg <= band.upperBound * 1.2 else { return nil }

        snooze(from: s.time)   // fire once
        return Candidate(sport: sport, startedAt: start, distance: dist)
    }

    private func classify(speed v: Double) -> Sport? {
        switch motion {
        case .automotive: return nil
        case .cycling: return Sport.ride.speedBand.contains(v) ? .ride : nil
        case .running: return Sport.run.speedBand.contains(v) ? .run : nil
        case .walking:
            if Sport.walk.speedBand.contains(v) { return .walk }
            return Sport.run.speedBand.contains(v) && v < 3.2 ? .run : nil
        case .stationary, .unknown:
            // No classifier opinion: speed alone, conservative bands.
            if Sport.walk.speedBand.contains(v) { return .walk }
            if (2.2...4.6).contains(v) { return .run }
            if (4.6...12).contains(v) { return .ride }
            return nil
        }
    }

    private func median(_ xs: [Double]) -> Double {
        let s = xs.sorted()
        return s.isEmpty ? 0 : (s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2)
    }
}
