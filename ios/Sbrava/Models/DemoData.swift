import Foundation
import SwiftData
import CoreLocation

/// Realistic mock history for showcasing a full profile. Every demo activity carries
/// `notes == DemoData.tag` so it can be removed without touching real recordings.
/// Triggered by Settings, or at launch with the argument `-seedDemo YES`.
enum DemoData {
    static let tag = "#demo"

    private struct Place { let name: String; let center: CLLocationCoordinate2D; let baseAlt: Double; let hilliness: Double }
    private static let sempione = Place(name: "Parco Sempione", center: .init(latitude: 45.4722, longitude: 9.1785), baseAlt: 122, hilliness: 2)
    private static let navigli = Place(name: "Navigli", center: .init(latitude: 45.4500, longitude: 9.1700), baseAlt: 113, hilliness: 1)
    private static let parcoNord = Place(name: "Parco Nord", center: .init(latitude: 45.5200, longitude: 9.2050), baseAlt: 150, hilliness: 6)
    private static let monza = Place(name: "Parco di Monza", center: .init(latitude: 45.6040, longitude: 9.2750), baseAlt: 175, hilliness: 8)
    private static let idroscalo = Place(name: "Idroscalo", center: .init(latitude: 45.4630, longitude: 9.2880), baseAlt: 105, hilliness: 1)
    private static let brianza = Place(name: "Brianza", center: .init(latitude: 45.6900, longitude: 9.3200), baseAlt: 260, hilliness: 60)
    private static let grigna = Place(name: "Grigna", center: .init(latitude: 45.9370, longitude: 9.3870), baseAlt: 750, hilliness: 0)

    private struct Plan {
        let daysAgo: Int; let hour: Int; let sport: Sport; let place: Place
        let km: Double; let speed: Double; let title: String?; let auto: Bool
    }

    @MainActor
    static func seed(into context: ModelContext) {
        remove(from: context)
        var rng = SeededRNG(seed: 0x5B7A)
        for p in plans() {
            let a = make(p, rng: &rng)
            context.insert(a)
        }
        try? context.save()
        let d = UserDefaults.standard
        d.set("Davide", forKey: "athleteName")
        d.set("davideghiotto", forKey: "athleteHandle")
    }

    @MainActor
    static func remove(from context: ModelContext) {
        let demo = (try? context.fetch(FetchDescriptor<Activity>(predicate: #Predicate { $0.notes == "#demo" }))) ?? []
        demo.forEach(context.delete)
        try? context.save()
    }

    // MARK: schedule

    /// ~10 weeks. The last 12 days are unbroken so the streak card shows off.
    private static func plans() -> [Plan] {
        var out: [Plan] = [
            .init(daysAgo: 0, hour: 7, sport: .run, place: sempione, km: 6.2, speed: 3.25, title: nil, auto: true),
            .init(daysAgo: 1, hour: 19, sport: .run, place: navigli, km: 8.4, speed: 3.15, title: "Navigli al tramonto", auto: false),
            .init(daysAgo: 2, hour: 7, sport: .run, place: sempione, km: 5.1, speed: 3.45, title: "Ripetute 6x400", auto: false),
            .init(daysAgo: 3, hour: 9, sport: .ride, place: brianza, km: 58, speed: 7.6, title: "Giro della Brianza", auto: true),
            .init(daysAgo: 4, hour: 18, sport: .run, place: parcoNord, km: 10.2, speed: 3.05, title: nil, auto: false),
            .init(daysAgo: 5, hour: 13, sport: .walk, place: sempione, km: 3.4, speed: 1.4, title: "Pausa pranzo", auto: true),
            .init(daysAgo: 6, hour: 8, sport: .hike, place: grigna, km: 12.6, speed: 1.05, title: "Grigna settentrionale", auto: false),
            .init(daysAgo: 7, hour: 7, sport: .run, place: navigli, km: 7.0, speed: 3.2, title: nil, auto: true),
            .init(daysAgo: 8, hour: 19, sport: .ride, place: idroscalo, km: 24, speed: 6.9, title: nil, auto: true),
            .init(daysAgo: 9, hour: 7, sport: .run, place: monza, km: 15.3, speed: 3.0, title: "Lungo nel Parco", auto: false),
            .init(daysAgo: 10, hour: 18, sport: .run, place: sempione, km: 5.0, speed: 3.6, title: "5k a tutta", auto: false),
            .init(daysAgo: 11, hour: 7, sport: .walk, place: navigli, km: 4.1, speed: 1.35, title: nil, auto: true),
        ]
        // Older weeks: 3-5 sessions a week, a long run each Sunday, a ride most Saturdays.
        let older: [(Int, Int, Sport, Place, Double, Double, String?)] = [
            (13, 7, .run, sempione, 6.0, 3.2, nil), (14, 9, .ride, brianza, 45, 7.3, nil), (15, 8, .run, monza, 18.1, 2.95, "Lungo domenicale"),
            (17, 19, .run, navigli, 8.0, 3.1, nil), (19, 7, .run, parcoNord, 9.5, 3.1, nil), (21, 10, .ride, idroscalo, 30, 7.0, nil),
            (22, 8, .run, monza, 16.0, 3.0, nil), (24, 7, .run, sempione, 5.0, 3.5, "Tempo run"), (26, 19, .run, navigli, 7.5, 3.15, nil),
            (28, 9, .ride, brianza, 72, 7.5, "Brianza lunga"), (29, 8, .run, monza, 21.1, 2.98, "Mezza di allenamento"),
            (31, 7, .run, sempione, 6.5, 3.2, nil), (33, 18, .run, parcoNord, 8.8, 3.05, nil), (35, 8, .hike, grigna, 11.0, 1.0, "Rifugio Brioschi"),
            (36, 8, .run, navigli, 14.0, 3.0, nil), (38, 7, .run, sempione, 5.2, 3.4, nil), (40, 19, .run, parcoNord, 10.0, 3.1, nil),
            (42, 9, .ride, idroscalo, 28, 6.8, nil), (43, 8, .run, monza, 15.0, 3.0, nil), (45, 7, .run, sempione, 6.0, 3.25, nil),
            (47, 19, .run, navigli, 9.0, 3.1, nil), (49, 9, .ride, brianza, 52, 7.2, nil), (50, 8, .run, monza, 14.2, 2.98, nil),
            (53, 7, .run, sempione, 5.5, 3.3, nil), (56, 8, .run, parcoNord, 12.0, 3.0, nil), (59, 7, .run, navigli, 6.0, 3.1, nil),
            (63, 8, .run, monza, 13.0, 2.95, nil), (66, 7, .run, sempione, 5.0, 3.15, "Primo 5k dell'anno"),
        ]
        out += older.map { .init(daysAgo: $0.0, hour: $0.1, sport: $0.2, place: $0.3, km: $0.4, speed: $0.5, title: $0.6, auto: false) }
        return out
    }

    // MARK: synthesis

    private static func make(_ p: Plan, rng: inout SeededRNG) -> Activity {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: -p.daysAgo, to: cal.startOfDay(for: Date()))!
        var start = cal.date(bySettingHour: p.hour, minute: Int.random(in: 0...45, using: &rng), second: 0, of: day)!
        // Today's activity must already be over.
        if p.daysAgo == 0, start.addingTimeInterval(p.km * 1000 / p.speed + 600) > Date() {
            start = Date().addingTimeInterval(-(p.km * 1000 / p.speed) - 3600)
        }

        let shape = loop(around: p.place.center, lengthKm: p.km, rng: &rng)
        let step: TimeInterval = p.sport == .ride ? 2 : 1
        var pts: [TrackPoint] = []
        var t = start.timeIntervalSinceReferenceDate
        var travelled = 0.0, moving = 0.0, gain = 0.0, maxV = 0.0
        var anchor: Double?
        var splits: [Split] = []
        var splitStart = (d: 0.0, m: 0.0, alt: 0.0)
        let total = p.km * 1000
        var stopLeft = 0.0
        let climb = p.place.hilliness

        while travelled < total {
            var v = p.speed * (1 + 0.07 * sin(t / 90) + Double.random(in: -0.04...0.04, using: &rng))
            if p.title?.contains("Ripetute") == true { v *= (Int(travelled / 400) % 2 == 0) ? 1.18 : 0.72 }
            if stopLeft > 0 { v = 0; stopLeft -= step }
            else if p.sport != .hike, Double.random(in: 0...1, using: &rng) < 0.0015 { stopLeft = Double.random(in: 15...60, using: &rng) }

            let frac = travelled / total
            let alt: Double = p.place.name == "Grigna"
                ? p.place.baseAlt + 1350 * sin(frac * .pi)                       // up and back down
                : p.place.baseAlt + climb * sin(frac * 2 * .pi * 3) + climb * 0.5 * sin(frac * 2 * .pi * 7)
            if v > 0, p.place.name == "Grigna" { v *= frac < 0.5 ? 0.75 : 1.25 }

            let c = point(on: shape, at: frac)
            let effort = p.sport == .ride ? v / 9 : v / 3.6
            let hr = v > 0 ? Int(118 + 48 * min(effort, 1.2) + 6 * sin(t / 70)) : 105
            pts.append(TrackPoint(lat: c.latitude, lon: c.longitude, alt: alt, t: t, speed: v,
                                  hAcc: Double.random(in: 3...7, using: &rng), hr: p.sport == .walk ? nil : hr))

            if let a = anchor {
                if alt - a >= 3 { gain += alt - a; anchor = alt } else if a - alt >= 3 { anchor = alt }
            } else { anchor = alt }

            travelled += v * step
            if v > 0 { moving += step }
            maxV = max(maxV, v)
            t += step

            if travelled - splitStart.d >= 1000 {
                splits.append(Split(index: splits.count + 1, distance: travelled - splitStart.d, movingTime: moving - splitStart.m, elevationDelta: alt - splitStart.alt))
                splitStart = (travelled, moving, alt)
            }
        }
        if travelled - splitStart.d > 50 {
            splits.append(Split(index: splits.count + 1, distance: travelled - splitStart.d, movingTime: moving - splitStart.m, elevationDelta: (pts.last?.alt ?? 0) - splitStart.alt))
        }

        let end = Date(timeIntervalSinceReferenceDate: t)
        let mix: [(String, Double)] = switch p.place.name {
        case "Grigna": [("sentiero", 0.78), ("sterrato", 0.17), ("asfalto", 0.05)]
        case "Parco di Monza", "Parco Nord": [("sterrato", 0.52), ("asfalto", 0.38), ("sentiero", 0.10)]
        case "Parco Sempione": [("sterrato", 0.46), ("asfalto", 0.54)]
        case "Brianza": [("asfalto", 0.91), ("sterrato", 0.09)]
        default: [("asfalto", 0.83), ("sterrato", 0.17)]
        }
        let terrain = MatchingService.Terrain(surfaces: mix.map { .init(kind: $0.0, meters: ($0.1 * travelled).rounded()) },
                                              ways: [], distance: travelled)
        let activity = Activity(sport: p.sport, title: p.title ?? Activity.defaultTitle(for: p.sport, at: start),
                        startDate: start, endDate: end, distance: travelled, movingTime: moving,
                        elapsedTime: end.timeIntervalSince(start), elevationGain: gain, maxSpeed: maxV,
                        autoDetected: p.auto, track: pts, splits: splits, notes: tag)
        activity.terrainData = try? JSONEncoder().encode(terrain)
        return activity
    }

    /// Wobbly closed loop scaled so its perimeter matches the target distance.
    private static func loop(around c: CLLocationCoordinate2D, lengthKm: Double, rng: inout SeededRNG) -> [CLLocationCoordinate2D] {
        let a1 = Double.random(in: 0.12...0.28, using: &rng), p1 = Double.random(in: 0...6, using: &rng)
        let a2 = Double.random(in: 0.04...0.12, using: &rng), p2 = Double.random(in: 0...6, using: &rng)
        let stretch = Double.random(in: 0.6...1.4, using: &rng)
        let n = 360
        func unit(_ i: Int) -> (Double, Double) {
            let th = Double(i) / Double(n) * 2 * .pi
            let r = 1 + a1 * sin(3 * th + p1) + a2 * sin(7 * th + p2)
            return (r * cos(th) * stretch, r * sin(th) / stretch)
        }
        var per = 0.0
        for i in 0..<n { let (x0, y0) = unit(i), (x1, y1) = unit(i + 1); per += hypot(x1 - x0, y1 - y0) }
        let scale = lengthKm * 1000 / per
        // Start/finish offset from the centre, like leaving from home.
        return (0...n).map { i in let (x, y) = unit(i); return GPSFilter.unproject(x: x * scale, y: y * scale, origin: c) }
    }

    private static func point(on shape: [CLLocationCoordinate2D], at frac: Double) -> CLLocationCoordinate2D {
        let f = min(max(frac, 0), 1) * Double(shape.count - 1)
        let i = Int(f), j = min(i + 1, shape.count - 1), k = f - Double(i)
        return .init(latitude: shape[i].latitude + (shape[j].latitude - shape[i].latitude) * k,
                     longitude: shape[i].longitude + (shape[j].longitude - shape[i].longitude) * k)
    }
}

/// Deterministic RNG so the demo profile looks the same on every seed.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
