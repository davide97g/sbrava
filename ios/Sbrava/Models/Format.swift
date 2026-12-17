import Foundation

enum Format {
    static func km(_ metres: Double, digits: Int = 2) -> String {
        (metres / 1000).formatted(.number.precision(.fractionLength(digits)))
    }

    /// 0:00 / 12:34 / 1:02:03
    static func duration(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// Pace in min/km as 5'12". Returns "-" when not meaningful.
    static func pace(_ secondsPerKm: TimeInterval) -> String {
        guard secondsPerKm.isFinite, secondsPerKm > 0, secondsPerKm < 60 * 60 else { return "-'--\"" }
        let s = Int(secondsPerKm.rounded())
        return String(format: "%d'%02d\"", s / 60, s % 60)
    }

    static func pace(speed: Double) -> String {
        speed > 0.3 ? pace(1000 / speed) : "-'--\""
    }

    static func kmh(_ speed: Double) -> String {
        (speed * 3.6).formatted(.number.precision(.fractionLength(1)))
    }

    static func metres(_ m: Double) -> String {
        Int(m.rounded()).formatted()
    }
}
