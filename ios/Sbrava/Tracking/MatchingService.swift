import Foundation
import SwiftData
import CoreLocation

/// Snaps a finished track onto OSM roads and trails via the sbrava API (Valhalla).
/// GPS stats stay the source of truth; the matched line is for drawing, plus the
/// terrain mix (asphalt / gravel / trail).
@MainActor
final class MatchingService {
    static let shared = MatchingService()

    struct Terrain: Codable, Hashable {
        struct Part: Codable, Hashable { let kind: String; let meters: Double }
        let surfaces: [Part]
        let ways: [Part]
        let distance: Double
    }

    private struct Response: Decodable {
        let coordinates: [[Double]]
        let distance: Double
        let matchedRatio: Double
        let surfaces: [Terrain.Part]
        let ways: [Terrain.Part]
    }

    private let base: URL? = (Bundle.main.object(forInfoDictionaryKey: "SBRAVA_API_URL") as? String)
        .flatMap { $0.isEmpty ? nil : URL(string: $0) }
    private let token = Bundle.main.object(forInfoDictionaryKey: "SBRAVA_API_TOKEN") as? String ?? ""
    private var inFlight = Set<UUID>()

    var isConfigured: Bool { base != nil && !token.isEmpty }

    /// Retries anything left pending (offline at finish time, server still building tiles...).
    func retryPending(in context: ModelContext) {
        guard isConfigured, TrackingSettings.shared.matchingEnabled else { return }
        let pending = (try? context.fetch(FetchDescriptor<Activity>(predicate: #Predicate { $0.matchState == "pending" }))) ?? []
        for a in pending.prefix(10) { Task { await match(a, context: context) } }
    }

    func enqueue(_ a: Activity, context: ModelContext?) {
        guard a.notes != DemoData.tag, TrackingSettings.shared.matchingEnabled else { return }
        a.matchState = "pending"
        try? context?.save()
        Task { await match(a, context: context) }
    }

    func match(_ a: Activity, context: ModelContext?) async {
        guard let base, !token.isEmpty, !inFlight.contains(a.id) else { return }
        let track = a.track
        guard track.count > 10 else { a.matchState = "skipped"; return }
        inFlight.insert(a.id)
        defer { inFlight.remove(a.id) }

        let step = max(1, track.count / 40_000)
        let points: [[Double]] = stride(from: 0, to: track.count, by: step).map {
            [track[$0].lat, track[$0].lon, track[$0].date.timeIntervalSince1970.rounded()]
        }
        let accs = track.map(\.hAcc).sorted()
        let body: [String: Any] = ["sport": a.sportRaw, "points": points, "accuracy": max(1, accs[accs.count / 2])]

        var req = URLRequest(url: base.appendingPathComponent("v1/match"))
        req.httpMethod = "POST"
        req.timeoutInterval = 45
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if status == 422 { a.matchState = "failed"; try? context?.save(); return }   // nothing to snap to
            guard status == 200 else { return }                                       // stay pending, retry later
            let r = try JSONDecoder().decode(Response.self, from: data)

            // Accept only a confident match that agrees with the GPS distance.
            let agrees = a.distance > 0 && abs(r.distance - a.distance) / a.distance <= 0.15
            guard r.matchedRatio >= 0.9, agrees, r.coordinates.count > 1 else {
                a.matchState = "failed"; try? context?.save(); return
            }
            let coords = r.coordinates.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil }
            a.matchedRouteData = try? PropertyListEncoder().encode(coords.map { [$0.latitude, $0.longitude] })
            a.terrainData = try? JSONEncoder().encode(Terrain(surfaces: r.surfaces, ways: r.ways, distance: r.distance))
            a.matchState = "done"
            try? context?.save()
        } catch {
            // Offline or timeout: keep "pending".
        }
    }
}

extension Activity {
    var matchedRoute: [CLLocationCoordinate2D]? {
        guard let d = matchedRouteData, let raw = try? PropertyListDecoder().decode([[Double]].self, from: d) else { return nil }
        return raw.map { .init(latitude: $0[0], longitude: $0[1]) }
    }

    var terrain: MatchingService.Terrain? {
        terrainData.flatMap { try? JSONDecoder().decode(MatchingService.Terrain.self, from: $0) }
    }
}
