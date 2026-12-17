import Foundation

/// Light gamification derived from history: XP, level, streak. No server needed.
struct AthleteProgress {
    let totalDistance: Double
    let totalActivities: Int
    let level: Int
    let levelProgress: Double      // 0...1 toward next level
    let streakDays: Int
    let activeDays: [Date: Int]

    init(activities: [Activity], today: Date = Date()) {
        let cal = Calendar.current
        totalDistance = activities.reduce(0) { $0 + $1.distance }
        totalActivities = activities.count
        // 10 XP per km, +25 per activity, +1 per 10 m climbed. Level n needs 100 * n^1.5 XP.
        let xp = activities.reduce(0.0) { $0 + $1.distance / 100 + 25 + $1.elevationGain / 10 }
        var lvl = 1
        while 100 * pow(Double(lvl), 1.5) <= xp { lvl += 1 }
        level = lvl
        let prev = lvl > 1 ? 100 * pow(Double(lvl - 1), 1.5) : 0
        let next = 100 * pow(Double(lvl), 1.5)
        levelProgress = min(1, max(0, (xp - prev) / (next - prev)))

        var days: [Date: Int] = [:]
        for a in activities { days[cal.startOfDay(for: a.startDate), default: 0] += 1 }
        activeDays = days

        // Streak: consecutive days with an activity, ending today or yesterday.
        var streak = 0
        var day = cal.startOfDay(for: today)
        if days[day] == nil { day = cal.date(byAdding: .day, value: -1, to: day)! }
        while days[day] != nil {
            streak += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        streakDays = streak
    }

    func weekDistance(of activities: [Activity], today: Date = Date()) -> Double {
        guard let week = Calendar.current.dateInterval(of: .weekOfYear, for: today) else { return 0 }
        return activities.filter { week.contains($0.startDate) }.reduce(0) { $0 + $1.distance }
    }
}

extension Activity {
    /// Projected points for thumbnails (equirectangular, metres).
    var thumbnailPoints: [CGPoint] {
        let t = track
        guard let o = t.first?.coordinate else { return [] }
        let simplified = Geo.simplify(t.map(\.coordinate), tolerance: 8)
        return simplified.map { let (x, y) = GPSFilter.project($0, origin: o); return CGPoint(x: x, y: y) }
    }
}
