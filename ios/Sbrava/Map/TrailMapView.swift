import SwiftUI
import MapLibre

/// Map style catalogue. Bundled style JSONs live in /map-styles (copied as a folder
/// reference); each points at OpenFreeMap vector tiles (OpenMapTiles schema, OSM data).
enum MapStyle: String, CaseIterable, Identifiable {
    case toonNight = "toon"
    case ghibliDay = "ghibli"
    case pixelQuest = "pixel"
    case neonArcade = "neon"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .toonNight: "Toon Night"
        case .ghibliDay: "Ghibli Day"
        case .pixelQuest: "Pixel Quest"
        case .neonArcade: "Neon Arcade"
        }
    }

    var url: URL {
        Bundle.main.url(forResource: rawValue, withExtension: "json", subdirectory: "map-styles")
            ?? Bundle.main.url(forResource: rawValue, withExtension: "json")
            ?? URL(string: "https://tiles.openfreemap.org/styles/dark")!
    }

    /// Route colour that reads best on this style.
    var routeColor: UIColor {
        switch self {
        case .toonNight, .neonArcade: UIColor(red: 0.776, green: 0.957, blue: 0.196, alpha: 1)
        case .ghibliDay: UIColor(red: 1.0, green: 0.42, blue: 0.36, alpha: 1)
        case .pixelQuest: UIColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1)
        }
    }

    /// Camera tilt that sells the 3D cel-shaded buildings (from the style proposals).
    var pitch: CGFloat {
        switch self { case .toonNight: 52; case .ghibliDay: 38; case .pixelQuest: 0; case .neonArcade: 58 }
    }

    static var current: MapStyle { MapStyle(rawValue: TrackingSettings.shared.mapStyleID) ?? .toonNight }
}

struct TrailMapView: UIViewRepresentable {
    var route: [CLLocationCoordinate2D]
    var style: MapStyle = .current
    var followsUser = true
    var interactive = true
    /// Frames the whole route (activity detail). Ignored when following the user.
    var fitRoute = false
    var edgePadding = UIEdgeInsets(top: 80, left: 40, bottom: 80, right: 40)

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(frame: .zero, styleURL: style.url)
        map.delegate = context.coordinator
        map.backgroundColor = UIColor(Palette.ink)
        map.logoView.isHidden = true                 // attribution button stays: OSM licence
        map.attributionButtonPosition = .bottomLeft
        map.compassViewPosition = .topRight
        map.showsUserLocation = followsUser
        map.isUserInteractionEnabled = interactive
        map.isRotateEnabled = false
        map.isPitchEnabled = true
        map.prefetchesTiles = true
        map.preferredFramesPerSecond = .lowPower      // map is a backdrop, save battery
        if followsUser { map.userTrackingMode = .follow; map.zoomLevel = 16 }
        context.coordinator.styleID = style
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        let c = context.coordinator
        c.pending = route
        c.routeColor = style.routeColor
        if c.styleID != style {
            c.styleID = style
            map.styleURL = style.url
        }
        c.apply(on: map)
        if fitRoute, !followsUser, route.count > 1, !c.didFit, map.style != nil {
            c.didFit = true
            var coords = route
            map.setVisibleCoordinates(&coords, count: UInt(coords.count), edgePadding: edgePadding, animated: false)
        }
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var pending: [CLLocationCoordinate2D] = []
        var routeColor: UIColor = .green
        var styleID: MapStyle?
        var didFit = false
        private var source: MLNShapeSource?

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            source = nil
            if let pitch = styleID?.pitch, mapView.userTrackingMode != .none {
                let cam = mapView.camera; cam.pitch = pitch; mapView.setCamera(cam, animated: false)
            }
            // Bundled styles already declare an empty `route` GeoJSON source + cel-shaded layers.
            if let existing = style.source(withIdentifier: "route") as? MLNShapeSource {
                source = existing
                apply(on: mapView)
                fitIfNeeded(mapView)
                return
            }
            // Remote fallback style: add our own casing + core.
            let src = MLNShapeSource(identifier: "route", shape: nil, options: nil)
            style.addSource(src)

            let casing = MLNLineStyleLayer(identifier: "route-casing", source: src)
            casing.lineColor = NSExpression(forConstantValue: UIColor(red: 0.06, green: 0.07, blue: 0.04, alpha: 1))
            casing.lineWidth = NSExpression(format: "mgl_interpolate:withCurveType:parameters:stops:($zoomLevel, 'exponential', 1.5, %@)",
                                            [12: 5, 16: 11, 19: 22])
            casing.lineCap = NSExpression(forConstantValue: "round")
            casing.lineJoin = NSExpression(forConstantValue: "round")

            let core = MLNLineStyleLayer(identifier: "route-core", source: src)
            core.lineColor = NSExpression(forConstantValue: routeColor)
            core.lineWidth = NSExpression(format: "mgl_interpolate:withCurveType:parameters:stops:($zoomLevel, 'exponential', 1.5, %@)",
                                          [12: 2.5, 16: 6, 19: 13])
            core.lineCap = NSExpression(forConstantValue: "round")
            core.lineJoin = NSExpression(forConstantValue: "round")

            style.addLayer(casing)
            style.addLayer(core)
            source = src
            apply(on: mapView)
            fitIfNeeded(mapView)
        }

        private func fitIfNeeded(_ mapView: MLNMapView) {
            guard !didFit, mapView.userTrackingMode == .none, pending.count > 1 else { return }
            didFit = true
            var coords = pending
            mapView.setVisibleCoordinates(&coords, count: UInt(coords.count),
                                          edgePadding: UIEdgeInsets(top: 60, left: 40, bottom: 60, right: 40), animated: false)
        }

        /// Pixel Quest's `sb-trees` fill pattern is generated here instead of a sprite sheet.
        func mapView(_ mapView: MLNMapView, didFailToLoadImage imageName: String) -> UIImage? {
            guard imageName == "sb-trees" else { return nil }
            return PixelArt.trees
        }

        func apply(on map: MLNMapView) {
            guard let source else { return }
            if pending.count > 1 {
                var coords = pending
                source.shape = MLNPolylineFeature(coordinates: &coords, count: UInt(coords.count))
            } else {
                source.shape = nil
            }
        }
    }
}

enum PixelArt {
    /// 16x16 RPG-overworld tree tile: two round canopies on grass, hard pixels.
    static let trees: UIImage = {
        let rows = [
            "gggggggggggggggg",
            "ggGGGgggggggGGGg",
            "gGTTTGggggggGTTG",
            "GTTLTTGgggggGTLG",
            "GTLLTTGggggGTTTG",
            "GTTTTTGgggggGTGg",
            "gGTTTGggggggbbgg",
            "ggGbGgggggggbbgg",
            "gggbggggggggggggg",
            "gggggggGGGgggggg",
            "ggggggGTTTGggggg",
            "gggggGTLTTTGgggg",
            "gggggGTTTTTGgggg",
            "ggggggGTTTGggggg",
            "gggggggGbGgggggg",
            "ggggggggbggggggg",
        ]
        let colors: [Character: UIColor] = [
            "g": UIColor(red: 0.36, green: 0.72, blue: 0.27, alpha: 1),
            "G": UIColor(red: 0.10, green: 0.30, blue: 0.12, alpha: 1),
            "T": UIColor(red: 0.18, green: 0.52, blue: 0.20, alpha: 1),
            "L": UIColor(red: 0.55, green: 0.85, blue: 0.35, alpha: 1),
            "b": UIColor(red: 0.42, green: 0.26, blue: 0.13, alpha: 1),
        ]
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16), format: fmt).image { ctx in
            for (y, row) in rows.prefix(16).enumerated() {
                for (x, ch) in row.prefix(16).enumerated() {
                    (colors[ch] ?? colors["g"]!).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }()
}
