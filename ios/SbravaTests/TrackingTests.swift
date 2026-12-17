import XCTest
import CoreLocation
@testable import Sbrava

final class ActivityDetectorTests: XCTestCase {
    private let origin = CLLocationCoordinate2D(latitude: 45.4722, longitude: 9.1785)

    /// Moves north at `speed` m/s, 1 Hz, for `seconds`, starting at `t0`.
    private func feed(_ d: inout ActivityDetector, speed: Double, seconds: Int, t0: Date, startY: Double = 0) -> ActivityDetector.Candidate? {
        var fired: ActivityDetector.Candidate?
        for i in 0..<seconds {
            let y = startY + speed * Double(i)
            let c = GPSFilter.unproject(x: 0, y: y, origin: origin)
            if let r = d.ingest(.init(time: t0.addingTimeInterval(Double(i)), coordinate: c, speed: speed, accuracy: 5)) {
                fired = fired ?? r
            }
        }
        return fired
    }

    func testRunStartIsDetected() {
        var d = ActivityDetector()
        let t0 = Date()
        _ = feed(&d, speed: 0, seconds: 30, t0: t0)
        let c = feed(&d, speed: 3.2, seconds: 90, t0: t0.addingTimeInterval(30))
        XCTAssertEqual(c?.sport, .run)
    }

    func testCarIsVetoedBySpeed() {
        var d = ActivityDetector()
        XCTAssertNil(feed(&d, speed: 22, seconds: 120, t0: Date()))
    }

    func testCarInSlowTrafficIsVetoedByMotion() {
        var d = ActivityDetector()
        let t0 = Date()
        d.ingest(motion: .automotive, at: t0)
        XCTAssertNil(feed(&d, speed: 3.5, seconds: 120, t0: t0))
    }

    func testWalkingIgnoredWhenDisabled() {
        var d = ActivityDetector()
        d.config.enabledSports = [.run, .ride]
        XCTAssertNil(feed(&d, speed: 1.4, seconds: 400, t0: Date()))
    }

    func testCyclingClassifiedWithMotionHint() {
        var d = ActivityDetector()
        let t0 = Date()
        d.ingest(motion: .cycling, at: t0)
        XCTAssertEqual(feed(&d, speed: 6.5, seconds: 120, t0: t0)?.sport, .ride)
    }

    func testFiresOnlyOnce() {
        var d = ActivityDetector()
        let t0 = Date()
        XCTAssertNotNil(feed(&d, speed: 3.0, seconds: 90, t0: t0))
        XCTAssertNil(feed(&d, speed: 3.0, seconds: 90, t0: t0.addingTimeInterval(90), startY: 270))
    }
}

final class GPSFilterTests: XCTestCase {
    func testRejectsTeleportGlitch() {
        var f = GPSFilter(sport: .run)
        f.maxAge = .infinity
        let o = CLLocationCoordinate2D(latitude: 45.4722, longitude: 9.1785)
        let now = Date()
        var accepted = 0
        for i in 0..<20 {
            let t = now.addingTimeInterval(Double(i) - 20)
            let y = Double(i) * 3
            let c = GPSFilter.unproject(x: 0, y: y, origin: o)
            let loc = CLLocation(coordinate: c, altitude: 120, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: t)
            if f.process(loc) != nil { accepted += 1 }
        }
        XCTAssertEqual(accepted, 20)
        // 400 m sideways in 1 s: impossible on foot.
        let glitch = GPSFilter.unproject(x: 400, y: 60, origin: o)
        let bad = CLLocation(coordinate: glitch, altitude: 120, horizontalAccuracy: 8, verticalAccuracy: 5, timestamp: now)
        XCTAssertNil(f.process(bad))
    }

    func testSmoothsJitterTowardsTruth() {
        var f = GPSFilter(sport: .run)
        f.maxAge = .infinity
        let o = CLLocationCoordinate2D(latitude: 45.4722, longitude: 9.1785)
        let now = Date()
        var maxErr = 0.0
        for i in 0..<10 {
            let noise = (i % 2 == 0 ? 1.0 : -1.0) * 6   // +-6 m zig-zag around a straight line
            let c = GPSFilter.unproject(x: noise, y: Double(i) * 3, origin: o)
            let loc = CLLocation(coordinate: c, altitude: 0, horizontalAccuracy: 8, verticalAccuracy: 5,
                                 timestamp: now.addingTimeInterval(Double(i) - 10))
            if let out = f.process(loc), i > 3 {
                let (x, _) = GPSFilter.project(out.coordinate, origin: o)
                maxErr = max(maxErr, abs(x))
            }
        }
        XCTAssertLessThan(maxErr, 4.5, "filtered lateral error should be well under the raw 6 m")
    }

    func testSimplifyKeepsEndpoints() {
        let o = CLLocationCoordinate2D(latitude: 45, longitude: 9)
        let line = (0..<100).map { GPSFilter.unproject(x: 0, y: Double($0), origin: o) }
        let s = Geo.simplify(line, tolerance: 1)
        XCTAssertEqual(s.count, 2)
    }
}

final class GPXAndSensorTests: XCTestCase {
    func testHeartRateParsing() {
        XCTAssertEqual(HeartRateMonitor.parse(Data([0x00, 142])), 142)            // 8-bit
        XCTAssertEqual(HeartRateMonitor.parse(Data([0x01, 0x2C, 0x01])), 300)    // 16-bit little endian
        XCTAssertNil(HeartRateMonitor.parse(Data([0x01, 0x2C])))
    }

    @MainActor
    func testGPXRoundTrip() throws {
        let o = CLLocationCoordinate2D(latitude: 45.47, longitude: 9.18)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let pts = (0..<600).map { i -> TrackPoint in
            let c = GPSFilter.unproject(x: 0, y: Double(i) * 3, origin: o)
            return TrackPoint(lat: c.latitude, lon: c.longitude, alt: 120 + Double(i % 50), t: t0.addingTimeInterval(Double(i)).timeIntervalSinceReferenceDate,
                              speed: 3, hAcc: 5, hr: 150)
        }
        let a = Activity(sport: .run, title: "Prova & test", startDate: t0, endDate: t0.addingTimeInterval(599),
                         distance: 1797, movingTime: 599, elapsedTime: 599, elevationGain: 0, maxSpeed: 3,
                         autoDetected: false, track: pts, splits: [])
        let xml = GPX.export(a)
        let parsed = try XCTUnwrap(GPX.parse(Data(xml.utf8)))
        XCTAssertEqual(parsed.points.count, 600)
        XCTAssertEqual(parsed.name, "Prova & test")
        XCTAssertEqual(parsed.points.first?.hr, 150)
        let back = try XCTUnwrap(GPX.makeActivity(from: parsed))
        XCTAssertEqual(back.sport, .run)
        XCTAssertEqual(back.distance, 1797, accuracy: 5)
        XCTAssertEqual(back.averageHeartRate ?? 0, 150, accuracy: 0.1)
        XCTAssertEqual(back.splits.count, 2)
    }
}
