import Foundation
import Observation

/// User-tunable tracking behaviour, persisted in UserDefaults.
@Observable
final class TrackingSettings {
    static let shared = TrackingSettings()
    private let d = UserDefaults.standard

    var autoDetectEnabled: Bool { didSet { d.set(autoDetectEnabled, forKey: "autoDetectEnabled") } }
    var detectRun: Bool { didSet { d.set(detectRun, forKey: "detectRun") } }
    var detectRide: Bool { didSet { d.set(detectRide, forKey: "detectRide") } }
    var detectWalk: Bool { didSet { d.set(detectWalk, forKey: "detectWalk") } }
    /// Minutes of being (pseudo) still before an in-progress activity is closed. Default 15.
    var stationaryTimeoutMinutes: Int { didSet { d.set(stationaryTimeoutMinutes, forKey: "stationaryTimeoutMinutes") } }
    /// Keep an auto-detected activity if the user never answers the prompt.
    var keepUnconfirmed: Bool { didSet { d.set(keepUnconfirmed, forKey: "keepUnconfirmed") } }
    var hapticsEnabled: Bool { didSet { d.set(hapticsEnabled, forKey: "hapticsEnabled") } }
    var mapStyleID: String { didSet { d.set(mapStyleID, forKey: "mapStyleID") } }
    var defaultSportRaw: String { didSet { d.set(defaultSportRaw, forKey: "defaultSport") } }
    var voiceEnabled: Bool { didSet { d.set(voiceEnabled, forKey: "voiceEnabled") } }
    var healthExport: Bool { didSet { d.set(healthExport, forKey: "healthExport") } }
    var weightKg: Double { didSet { d.set(weightKg, forKey: "weightKg") } }
    var matchingEnabled: Bool { didSet { d.set(matchingEnabled, forKey: "matchingEnabled") } }

    init() {
        d.register(defaults: [
            "autoDetectEnabled": true, "detectRun": true, "detectRide": true, "detectWalk": false,
            "stationaryTimeoutMinutes": 15, "keepUnconfirmed": true, "hapticsEnabled": true,
            "mapStyleID": "toon", "defaultSport": Sport.run.rawValue,
            "voiceEnabled": true, "matchingEnabled": true, "healthExport": false, "weightKg": 72.0,
        ])
        autoDetectEnabled = d.bool(forKey: "autoDetectEnabled")
        detectRun = d.bool(forKey: "detectRun")
        detectRide = d.bool(forKey: "detectRide")
        detectWalk = d.bool(forKey: "detectWalk")
        stationaryTimeoutMinutes = d.integer(forKey: "stationaryTimeoutMinutes")
        keepUnconfirmed = d.bool(forKey: "keepUnconfirmed")
        hapticsEnabled = d.bool(forKey: "hapticsEnabled")
        mapStyleID = d.string(forKey: "mapStyleID") ?? "toon"
        defaultSportRaw = d.string(forKey: "defaultSport") ?? Sport.run.rawValue
        voiceEnabled = d.bool(forKey: "voiceEnabled")
        healthExport = d.bool(forKey: "healthExport")
        weightKg = d.double(forKey: "weightKg")
        matchingEnabled = d.bool(forKey: "matchingEnabled")
    }

    var stationaryTimeout: TimeInterval { TimeInterval(stationaryTimeoutMinutes * 60) }
    var defaultSport: Sport { Sport(rawValue: defaultSportRaw) ?? .run }

    var enabledSports: Set<Sport> {
        var s = Set<Sport>()
        if detectRun { s.insert(.run) }
        if detectRide { s.insert(.ride) }
        if detectWalk { s.formUnion([.walk]) }
        return s
    }
}
