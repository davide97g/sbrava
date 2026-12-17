import Foundation
import CoreLocation

/// GPX 1.1 with Garmin TrackPointExtension for heart rate (what Strava, Garmin, Komoot read).
enum GPX {
    static func export(_ a: Activity) -> String {
        let iso = ISO8601DateFormatter()
        var s = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="sbrava" xmlns="http://www.topografix.com/GPX/1/1" \
        xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">
        <metadata><time>\(iso.string(from: a.startDate))</time></metadata>
        <trk><name>\(escape(a.title))</name><type>\(gpxType(a.sport))</type><trkseg>

        """
        for p in a.track {
            s += "<trkpt lat=\"\(String(format: "%.7f", p.lat))\" lon=\"\(String(format: "%.7f", p.lon))\">"
            s += "<ele>\(String(format: "%.1f", p.alt))</ele><time>\(iso.string(from: p.date))</time>"
            if let hr = p.hr {
                s += "<extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>\(hr)</gpxtpx:hr></gpxtpx:TrackPointExtension></extensions>"
            }
            s += "</trkpt>\n"
        }
        s += "</trkseg></trk></gpx>\n"
        return s
    }

    /// Writes to a temp file named after the activity, for ShareLink / Files.
    static func file(for a: Activity) -> URL {
        let safe = a.title.replacingOccurrences(of: "[^A-Za-z0-9 _-]", with: "", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe.isEmpty ? "sbrava" : safe).gpx")
        try? export(a).data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    private static func gpxType(_ s: Sport) -> String {
        switch s { case .run: "running"; case .walk: "walking"; case .hike: "hiking"; case .ride: "cycling" }
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    // MARK: import

    struct Parsed {
        var name: String?
        var type: String?
        var points: [(lat: Double, lon: Double, ele: Double?, time: Date?, hr: Int?)] = []
    }

    static func parse(_ data: Data) -> Parsed? {
        let d = ParserDelegate()
        let p = XMLParser(data: data)
        p.delegate = d
        guard p.parse(), !d.result.points.isEmpty else { return nil }
        return d.result
    }

    /// Re-derives every stat with the same rules as live recording (moving time, gain dead-band, splits).
    static func makeActivity(from g: Parsed, fallbackSport: Sport = .run) -> Activity? {
        let sport: Sport = switch g.type?.lowercased() {
        case .some(let t) where t.contains("cycl") || t.contains("bik") || t.contains("ride"): .ride
        case .some(let t) where t.contains("hik"): .hike
        case .some(let t) where t.contains("walk"): .walk
        case .some(let t) where t.contains("run"): .run
        default: fallbackSport
        }
        let now = Date()
        var pts: [TrackPoint] = []
        for (i, p) in g.points.enumerated() {
            let t = (p.time ?? now.addingTimeInterval(Double(i))).timeIntervalSinceReferenceDate
            pts.append(TrackPoint(lat: p.lat, lon: p.lon, alt: p.ele ?? 0, t: t, speed: 0, hAcc: 5, hr: p.hr))
        }
        guard pts.count > 1 else { return nil }

        var distance = 0.0, moving = 0.0, gain = 0.0, maxV = 0.0
        var anchor: Double? = pts.first?.alt
        var splits: [Split] = []
        var splitStart = (d: 0.0, m: 0.0, alt: pts[0].alt)
        for i in 1..<pts.count {
            let d = Geo.distance(pts[i - 1].coordinate, pts[i].coordinate)
            let dt = max(pts[i].t - pts[i - 1].t, 0.001)
            let v = d / dt
            pts[i].speed = v
            if v > sport.stoppedSpeed, v < sport.maxSpeed * 1.5 {
                distance += d; moving += dt; maxV = max(maxV, v)
            }
            if let a = anchor {
                if pts[i].alt - a >= 3 { gain += pts[i].alt - a; anchor = pts[i].alt }
                else if a - pts[i].alt >= 3 { anchor = pts[i].alt }
            }
            if distance - splitStart.d >= 1000 {
                splits.append(Split(index: splits.count + 1, distance: distance - splitStart.d, movingTime: moving - splitStart.m, elevationDelta: pts[i].alt - splitStart.alt))
                splitStart = (distance, moving, pts[i].alt)
            }
        }
        if distance - splitStart.d > 50 {
            splits.append(Split(index: splits.count + 1, distance: distance - splitStart.d, movingTime: moving - splitStart.m, elevationDelta: (pts.last?.alt ?? 0) - splitStart.alt))
        }
        let start = pts.first!.date, end = pts.last!.date
        return Activity(sport: sport, title: g.name ?? Activity.defaultTitle(for: sport, at: start),
                        startDate: start, endDate: end, distance: distance, movingTime: moving,
                        elapsedTime: end.timeIntervalSince(start), elevationGain: gain, maxSpeed: maxV,
                        autoDetected: false, track: pts, splits: splits, notes: "")
    }

    private final class ParserDelegate: NSObject, XMLParserDelegate {
        var result = Parsed()
        private var text = ""
        private var cur: (lat: Double, lon: Double, ele: Double?, time: Date?, hr: Int?)?
        private var inTrk = false
        private let iso = ISO8601DateFormatter()
        private let isoFrac: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()

        func parser(_ p: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
            text = ""
            let name = el.split(separator: ":").last.map(String.init) ?? el
            if name == "trk" { inTrk = true }
            if name == "trkpt" || name == "rtept", let lat = a["lat"].flatMap(Double.init), let lon = a["lon"].flatMap(Double.init) {
                cur = (lat, lon, nil, nil, nil)
            }
        }

        func parser(_ p: XMLParser, foundCharacters s: String) { text += s }

        func parser(_ p: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
            let name = el.split(separator: ":").last.map(String.init) ?? el
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch name {
            case "ele": cur?.ele = Double(t)
            case "time": if cur != nil { cur?.time = iso.date(from: t) ?? isoFrac.date(from: t) }
            case "hr": cur?.hr = Int(t)
            case "name": if inTrk, result.name == nil, cur == nil, !t.isEmpty { result.name = t }
            case "type": if inTrk, cur == nil { result.type = t }
            case "trkpt", "rtept": if let c = cur { result.points.append(c) }; cur = nil
            default: break
            }
            text = ""
        }
    }
}
