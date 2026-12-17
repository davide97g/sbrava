import Foundation
import CoreLocation

enum Sport: String, Codable, CaseIterable, Identifiable {
    case run, walk, hike, ride

    var id: String { rawValue }

    var label: String {
        switch self {
        case .run: "Corsa"
        case .walk: "Camminata"
        case .hike: "Escursione"
        case .ride: "Bici"
        }
    }

    var symbol: String {
        switch self {
        case .run: "figure.run"
        case .walk: "figure.walk"
        case .hike: "figure.hiking"
        case .ride: "figure.outdoor.cycle"
        }
    }

    /// Plausible speed band (m/s) for auto-detection. Above `maxSpeed` we assume a vehicle.
    var speedBand: ClosedRange<Double> {
        switch self {
        case .walk, .hike: 0.9...2.1
        case .run: 2.1...6.8
        case .ride: 3.0...16.0
        }
    }

    /// Hard ceiling: any sample above this while recording is treated as a GPS glitch.
    var maxSpeed: Double {
        switch self {
        case .walk, .hike: 4
        case .run: 10
        case .ride: 25
        }
    }

    /// Below this smoothed speed we consider the athlete stopped (moving-time, auto-stop timer).
    var stoppedSpeed: Double {
        switch self {
        case .walk, .hike: 0.35
        case .run: 0.6
        case .ride: 1.0
        }
    }

    /// Kalman process noise: expected acceleration variance (m/s^2)^2.
    var processNoise: Double {
        switch self {
        case .walk, .hike: 0.6
        case .run: 1.8
        case .ride: 4.0
        }
    }

    var showsPace: Bool { self != .ride }

    var clActivityType: CLActivityType {
        self == .ride ? .otherNavigation : .fitness
    }
}
