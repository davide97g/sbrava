import Foundation
import SwiftData
import CoreLocation

/// One filtered sample of the track. Kept small: a 3h ride at 1 Hz is ~10k points.
struct TrackPoint: Codable, Hashable {
    var lat: Double
    var lon: Double
    var alt: Double          // metres, barometric-corrected when available
    var t: TimeInterval      // since reference date
    var speed: Double        // smoothed m/s
    var hAcc: Double
    var hr: Int? = nil        // bpm from a BLE strap, when connected

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    var date: Date { Date(timeIntervalSinceReferenceDate: t) }
}

struct Split: Codable, Hashable, Identifiable {
    var index: Int           // 1-based km
    var distance: Double     // metres actually covered (last split may be partial)
    var movingTime: TimeInterval
    var elevationDelta: Double
    var id: Int { index }
    var pace: TimeInterval { distance > 0 ? movingTime / (distance / 1000) : 0 }
}

@Model
final class Activity {
    @Attribute(.unique) var id: UUID
    var sportRaw: String
    var title: String
    var startDate: Date
    var endDate: Date
    var distance: Double
    var movingTime: TimeInterval
    var elapsedTime: TimeInterval
    var elevationGain: Double
    var maxSpeed: Double
    var autoDetected: Bool
    var notes: String
    var averageHeartRate: Double? = nil
    var maxHeartRate: Int? = nil
    /// OSM map matching: nil (never tried), pending, done, failed, skipped.
    var matchState: String? = nil
    @Attribute(.externalStorage) var matchedRouteData: Data? = nil
    var terrainData: Data? = nil
    @Attribute(.externalStorage) var trackData: Data
    var splitsData: Data

    init(id: UUID = UUID(), sport: Sport, title: String, startDate: Date, endDate: Date,
         distance: Double, movingTime: TimeInterval, elapsedTime: TimeInterval,
         elevationGain: Double, maxSpeed: Double, autoDetected: Bool,
         track: [TrackPoint], splits: [Split], notes: String = "") {
        self.id = id
        self.sportRaw = sport.rawValue
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.distance = distance
        self.movingTime = movingTime
        self.elapsedTime = elapsedTime
        self.elevationGain = elevationGain
        self.maxSpeed = maxSpeed
        self.autoDetected = autoDetected
        self.notes = notes
        self.trackData = (try? TrackCodec.encode(track)) ?? Data()
        self.splitsData = (try? JSONEncoder().encode(splits)) ?? Data()
        let hrs = track.compactMap(\.hr)
        if !hrs.isEmpty {
            self.averageHeartRate = Double(hrs.reduce(0, +)) / Double(hrs.count)
            self.maxHeartRate = hrs.max()
        }
    }

    var sport: Sport { Sport(rawValue: sportRaw) ?? .run }
    var track: [TrackPoint] { (try? TrackCodec.decode(trackData)) ?? [] }
    var splits: [Split] { (try? JSONDecoder().decode([Split].self, from: splitsData)) ?? [] }
    var averagePace: TimeInterval { distance > 0 ? movingTime / (distance / 1000) : 0 }
    var averageSpeed: Double { movingTime > 0 ? distance / movingTime : 0 }

    /// MET-based estimate (Compendium of Physical Activities), body weight from settings.
    var estimatedCalories: Double {
        let kmh = averageSpeed * 3.6
        let met: Double = switch sport {
        case .run: max(6, 1.0 * kmh)            // ~1 MET per km/h running
        case .walk: kmh < 4.5 ? 3.0 : 4.3
        case .hike: 6.0 + elevationGain / max(distance, 1) * 40
        case .ride: kmh < 16 ? 4.0 : kmh < 20 ? 6.8 : kmh < 25 ? 8.0 : 10.0
        }
        return met * TrackingSettings.shared.weightKg * movingTime / 3600
    }
}

enum TrackCodec {
    static func encode(_ pts: [TrackPoint]) throws -> Data {
        let enc = PropertyListEncoder()
        enc.outputFormat = .binary
        return try enc.encode(pts)
    }
    static func decode(_ data: Data) throws -> [TrackPoint] {
        try PropertyListDecoder().decode([TrackPoint].self, from: data)
    }
}

extension Activity {
    static func defaultTitle(for sport: Sport, at date: Date) -> String {
        let h = Calendar.current.component(.hour, from: date)
        let slot = switch h {
        case 5..<12: "mattutina"
        case 12..<14: "di pranzo"
        case 14..<18: "pomeridiana"
        case 18..<22: "serale"
        default: "notturna"
        }
        return "\(sport.label) \(slot)"
    }
}
