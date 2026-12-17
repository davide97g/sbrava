import Foundation
import CoreLocation

/// Constant-velocity Kalman filter for one axis (position + velocity), metres.
struct Kalman1D {
    var x: Double
    var v: Double = 0
    var p00: Double, p01: Double = 0, p10: Double = 0, p11: Double = 25

    init(x: Double, variance: Double) {
        self.x = x
        self.p00 = variance
    }

    mutating func predict(dt: Double, q: Double) {
        x += v * dt
        let dt2 = dt * dt, dt3 = dt2 * dt, dt4 = dt3 * dt
        let n00 = p00 + dt * (p10 + p01) + dt2 * p11 + q * dt4 / 4
        let n01 = p01 + dt * p11 + q * dt3 / 2
        let n10 = p10 + dt * p11 + q * dt3 / 2
        let n11 = p11 + q * dt2
        p00 = n00; p01 = n01; p10 = n10; p11 = n11
    }

    /// Returns the normalised innovation squared (for outlier gating) before applying.
    func innovation(z: Double, r: Double) -> Double {
        let y = z - x
        return y * y / (p00 + r)
    }

    mutating func update(z: Double, r: Double) {
        let s = p00 + r
        let k0 = p00 / s, k1 = p10 / s
        let y = z - x
        x += k0 * y
        v += k1 * y
        let n00 = (1 - k0) * p00, n01 = (1 - k0) * p01
        let n10 = p10 - k1 * p00, n11 = p11 - k1 * p01
        p00 = n00; p01 = n01; p10 = n10; p11 = n11
    }
}

/// Cleans raw CoreLocation fixes into a smooth, glitch-free track.
///
/// Pipeline per fix:
///  1. drop stale / cached / invalid / low-accuracy fixes
///  2. project to a local tangent plane (metres) around the first fix
///  3. gate by Mahalanobis distance and by physically impossible speed for the sport
///  4. Kalman predict + update, measurement noise = horizontalAccuracy^2
/// A run of consecutive rejections resets the filter (we were wrong, not the GPS).
struct GPSFilter {
    struct Output {
        let coordinate: CLLocationCoordinate2D
        let speed: Double
        let accuracy: Double
        let timestamp: Date
        let altitude: Double
    }

    var sport: Sport
    var maxAccuracy: Double = 25
    var sessionStart: Date = .distantPast
    /// Fixes older than this are cached/queued junk (e.g. first fix after wake). Tests relax it.
    var maxAge: TimeInterval = 10

    private var origin: CLLocationCoordinate2D?
    private var kx: Kalman1D?
    private var ky: Kalman1D?
    private var lastT: Date?
    private var rejectStreak = 0
    private var altEMA: Double?

    init(sport: Sport) { self.sport = sport }

    mutating func reset() {
        origin = nil; kx = nil; ky = nil; lastT = nil; rejectStreak = 0; altEMA = nil
    }

    mutating func process(_ loc: CLLocation) -> Output? {
        // 1. basic validity
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= maxAccuracy else { return nil }
        guard loc.timestamp >= sessionStart.addingTimeInterval(-2) else { return nil }
        guard abs(loc.timestamp.timeIntervalSinceNow) < maxAge else { return nil }
        if let lastT, loc.timestamp <= lastT { return nil }

        let r = max(loc.horizontalAccuracy, 3)
        let r2 = r * r

        guard let origin, var kx, var ky, let lastT else {
            origin = loc.coordinate
            kx = Kalman1D(x: 0, variance: r2)
            ky = Kalman1D(x: 0, variance: r2)
            self.lastT = loc.timestamp
            altEMA = loc.altitude
            return Output(coordinate: loc.coordinate, speed: 0, accuracy: r, timestamp: loc.timestamp, altitude: loc.altitude)
        }

        let (zx, zy) = Self.project(loc.coordinate, origin: origin)
        let dt = min(max(loc.timestamp.timeIntervalSince(lastT), 0.05), 30)

        kx.predict(dt: dt, q: sport.processNoise)
        ky.predict(dt: dt, q: sport.processNoise)

        // 3. gating: chi-square 2 dof at 99.9% ~ 13.8; impossible jump for this sport
        let d2 = kx.innovation(z: zx, r: r2) + ky.innovation(z: zy, r: r2)
        let jump = hypot(zx - kx.x, zy - ky.x)
        let impliedSpeed = jump / dt
        if d2 > 13.8 && impliedSpeed > sport.maxSpeed {
            rejectStreak += 1
            if rejectStreak >= 4 { reset() }  // sustained disagreement: re-anchor on next fix
            else { self.kx = kx; self.ky = ky; self.lastT = loc.timestamp }
            return nil
        }
        rejectStreak = 0

        kx.update(z: zx, r: r2)
        ky.update(z: zy, r: r2)
        self.kx = kx; self.ky = ky; self.lastT = loc.timestamp

        var speed = hypot(kx.v, ky.v)
        // Blend with Doppler speed when the chip reports it: it is far less noisy than position.
        if loc.speed >= 0, loc.speedAccuracy >= 0, loc.speedAccuracy < 1.5 {
            speed = 0.6 * loc.speed + 0.4 * speed
        }
        if speed > sport.maxSpeed { speed = sport.maxSpeed }

        // Altitude: light EMA on GPS altitude; barometer refinement happens in RecordingSession.
        if loc.verticalAccuracy >= 0, loc.verticalAccuracy < 20 {
            altEMA = (altEMA ?? loc.altitude) * 0.8 + loc.altitude * 0.2
        }

        return Output(coordinate: Self.unproject(x: kx.x, y: ky.x, origin: origin),
                      speed: speed, accuracy: r, timestamp: loc.timestamp,
                      altitude: altEMA ?? loc.altitude)
    }

    // Local equirectangular projection: sub-centimetre error over a few tens of km.
    static func project(_ c: CLLocationCoordinate2D, origin o: CLLocationCoordinate2D) -> (Double, Double) {
        let mPerDegLat = 111_132.92 - 559.82 * cos(2 * o.latitude.radians)
        let mPerDegLon = 111_412.84 * cos(o.latitude.radians)
        return ((c.longitude - o.longitude) * mPerDegLon, (c.latitude - o.latitude) * mPerDegLat)
    }

    static func unproject(x: Double, y: Double, origin o: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let mPerDegLat = 111_132.92 - 559.82 * cos(2 * o.latitude.radians)
        let mPerDegLon = 111_412.84 * cos(o.latitude.radians)
        return .init(latitude: o.latitude + y / mPerDegLat, longitude: o.longitude + x / mPerDegLon)
    }
}

extension Double {
    var radians: Double { self * .pi / 180 }
}

enum Geo {
    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    /// Douglas-Peucker in local metres; used for drawing, never for stats.
    static func simplify(_ pts: [CLLocationCoordinate2D], tolerance: Double) -> [CLLocationCoordinate2D] {
        guard pts.count > 2, let o = pts.first else { return pts }
        let xy = pts.map { GPSFilter.project($0, origin: o) }
        var keep = [Bool](repeating: false, count: pts.count)
        keep[0] = true; keep[pts.count - 1] = true
        var stack = [(0, pts.count - 1)]
        while let (s, e) = stack.popLast() {
            guard e > s + 1 else { continue }
            let (ax, ay) = xy[s], (bx, by) = xy[e]
            let dx = bx - ax, dy = by - ay
            let len2 = dx * dx + dy * dy
            var maxD = 0.0, idx = s
            for i in (s + 1)..<e {
                let (px, py) = xy[i]
                var t = len2 > 0 ? ((px - ax) * dx + (py - ay) * dy) / len2 : 0
                t = min(max(t, 0), 1)
                let d = hypot(px - (ax + t * dx), py - (ay + t * dy))
                if d > maxD { maxD = d; idx = i }
            }
            if maxD > tolerance { keep[idx] = true; stack.append((s, idx)); stack.append((idx, e)) }
        }
        return pts.enumerated().compactMap { keep[$0.offset] ? $0.element : nil }
    }
}
