import SwiftUI
import Charts
import SwiftData

struct ActivityDetailView: View {
    @Bindable var activity: Activity
    var isSummary = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmDelete = false
    @State private var gpxURL: URL?
    @State private var showRawGPS = false

    var body: some View {
        let track = activity.track
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                let matched = activity.matchedRoute
                TrailMapView(route: (showRawGPS ? nil : matched) ?? Geo.simplify(track.map(\.coordinate), tolerance: 2),
                             followsUser: false, interactive: !isSummary, fitRoute: true)
                    .id(showRawGPS)
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if matched != nil {
                            Button { showRawGPS.toggle() } label: {
                                MapChip { Label(showRawGPS ? "GPS grezzo" : "Allineato ai sentieri", systemImage: showRawGPS ? "location" : "point.topleft.down.to.point.bottomright.curvepath") }
                            }
                            .padding(10)
                            .accessibilityHint("Alterna tra percorso allineato e traccia GPS")
                        } else if activity.matchState == "pending" {
                            MapChip { Label("Allineamento…", systemImage: "arrow.triangle.2.circlepath") }.padding(10)
                        }
                    }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: activity.sport.symbol)
                        Text(activity.startDate.formatted(date: .complete, time: .shortened))
                    }
                    .font(.sbCaption).foregroundStyle(Palette.muted)
                    TextField("Titolo", text: $activity.title)
                        .font(.sbTitle).foregroundStyle(Palette.text)
                    if activity.autoDetected {
                        Label("Avviata in automatico", systemImage: "sparkles").font(.sbLabel).foregroundStyle(Palette.lime)
                    }
                }

                statsGrid

                if let terrain = activity.terrain, !terrain.surfaces.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Terreno").font(.sbHeadline).foregroundStyle(Palette.text)
                            TerrainBar(parts: terrain.surfaces)
                        }
                    }
                }

                let splits = activity.splits
                if activity.sport.showsPace, splits.count > 1 {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Parziali").font(.sbHeadline).foregroundStyle(Palette.text)
                            SplitsChart(splits: splits)
                        }
                    }
                }

                if track.count > 10 {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Altimetria").font(.sbHeadline).foregroundStyle(Palette.text)
                            ElevationChart(track: track)
                        }
                    }
                }

                if track.contains(where: { $0.hr != nil }) {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Battito").font(.sbHeadline).foregroundStyle(Palette.text)
                            HeartRateChart(track: track)
                        }
                    }
                }

                if !isSummary {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Elimina attività", systemImage: "trash").font(.sbHeadline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .foregroundStyle(Palette.danger)
                    .padding(.top, Space.l)
                }
            }
            .padding(Space.m)
        }
        .background(Palette.ink)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let gpxURL {
                    ShareLink(item: gpxURL) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Esporta GPX")
                }
            }
            if isSummary {
                ToolbarItem(placement: .confirmationAction) { Button("Fatto") { dismiss() }.fontWeight(.bold) }
            }
        }
        .task { gpxURL = GPX.file(for: activity) }
        .confirmationDialog("Eliminare questa attività?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { context.delete(activity); try? context.save(); dismiss() }
        } message: { Text("Il percorso e le statistiche verranno rimossi.") }
    }

    private var statsGrid: some View {
        let cols = [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)]
        return Card {
            LazyVGrid(columns: cols, alignment: .leading, spacing: 18) {
                StatBlock(value: Format.km(activity.distance), unit: "km", label: "Distanza", size: 22)
                StatBlock(value: Format.duration(activity.movingTime), unit: nil, label: "In movimento", size: 22)
                if activity.sport.showsPace {
                    StatBlock(value: Format.pace(activity.averagePace), unit: "/km", label: "Passo medio", size: 22)
                } else {
                    StatBlock(value: Format.kmh(activity.averageSpeed), unit: "km/h", label: "Media", size: 22)
                }
                StatBlock(value: Format.metres(activity.elevationGain), unit: "m", label: "Dislivello", size: 22)
                StatBlock(value: Format.duration(activity.elapsedTime), unit: nil, label: "Tempo totale", size: 22)
                StatBlock(value: Format.kmh(activity.maxSpeed), unit: "km/h", label: "Velocità max", size: 22)
                StatBlock(value: "\(Int(activity.estimatedCalories.rounded()))", unit: "kcal", label: "Calorie", size: 22)
                if let avg = activity.averageHeartRate {
                    StatBlock(value: "\(Int(avg.rounded()))", unit: "bpm", label: "Battito medio", size: 22)
                }
                if let mx = activity.maxHeartRate {
                    StatBlock(value: "\(mx)", unit: "bpm", label: "Battito max", size: 22)
                }
            }
        }
    }
}

private struct SplitsChart: View {
    let splits: [Split]
    var body: some View {
        let best = splits.filter { $0.distance > 500 }.map(\.pace).min() ?? 0
        Chart(splits) { s in
            BarMark(x: .value("Passo", s.pace / 60), y: .value("Km", "\(s.index)"))
                .foregroundStyle(s.pace == best ? Palette.lime : Palette.faint)
                .cornerRadius(6)
                .annotation(position: .trailing) {
                    Text(Format.pace(s.pace)).font(.sbLabel).foregroundStyle(Palette.muted)
                }
        }
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks { _ in AxisValueLabel().font(.sbLabel).foregroundStyle(Palette.muted) } }
        .frame(height: CGFloat(splits.count) * 30)
        .accessibilityLabel("Parziali per chilometro, il più veloce evidenziato")
    }
}

/// Asphalt / gravel / trail share. Lime family only, labelled so colour is not the only cue.
struct TerrainBar: View {
    let parts: [MatchingService.Terrain.Part]

    private func color(_ kind: String) -> Color {
        switch kind {
        case "asfalto": Palette.faint
        case "sterrato": Palette.limeDeep
        case "sentiero": Palette.lime
        default: Palette.surfaceHi
        }
    }
    private func label(_ kind: String) -> String {
        switch kind { case "asfalto": "Asfalto"; case "sterrato": "Sterrato"; case "sentiero": "Sentiero"; default: "Altro" }
    }

    var body: some View {
        let total = max(parts.reduce(0) { $0 + $1.meters }, 1)
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { g in
                HStack(spacing: 3) {
                    ForEach(parts, id: \.kind) { p in
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color(p.kind))
                            .frame(width: max(4, (g.size.width - CGFloat(parts.count - 1) * 3) * p.meters / total))
                    }
                }
            }
            .frame(height: 14)
            HStack(spacing: 16) {
                ForEach(parts, id: \.kind) { p in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(color(p.kind)).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(label(p.kind)).font(.sbCaption).foregroundStyle(Palette.text)
                            Text("\(Format.km(p.meters, digits: 1)) km · \(Int((p.meters / total * 100).rounded()))%")
                                .font(.sbLabel).foregroundStyle(Palette.muted).monospacedDigit()
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HeartRateChart: View {
    let track: [TrackPoint]
    var body: some View {
        let step = max(1, track.count / 240)
        let t0 = track.first?.t ?? 0
        let pts: [(Double, Int)] = stride(from: 0, to: track.count, by: step).compactMap { i in
            track[i].hr.map { ((track[i].t - t0) / 60, $0) }
        }
        Chart(pts, id: \.0) { m, hr in
            LineMark(x: .value("min", m), y: .value("bpm", hr))
                .foregroundStyle(Palette.danger).lineStyle(.init(lineWidth: 2))
                .interpolationMethod(.catmullRom)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.sbLabel).foregroundStyle(Palette.muted) } }
        .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Palette.stroke); AxisValueLabel().font(.sbLabel).foregroundStyle(Palette.muted) } }
        .frame(height: 120)
    }
}

private struct ElevationChart: View {
    let track: [TrackPoint]
    var body: some View {
        let samples = Self.profile(track)
        Chart(samples, id: \.0) { d, alt in
            AreaMark(x: .value("km", d / 1000), y: .value("m", alt))
                .foregroundStyle(LinearGradient(colors: [Palette.lime.opacity(0.45), Palette.lime.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("km", d / 1000), y: .value("m", alt))
                .foregroundStyle(Palette.lime).lineStyle(.init(lineWidth: 2))
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.sbLabel).foregroundStyle(Palette.muted) } }
        .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Palette.stroke); AxisValueLabel().font(.sbLabel).foregroundStyle(Palette.muted) } }
        .frame(height: 140)
    }

    /// (cumulative distance, altitude), decimated to ~200 points.
    static func profile(_ t: [TrackPoint]) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        var d = 0.0
        let step = max(1, t.count / 200)
        for i in t.indices {
            if i > 0 { d += Geo.distance(t[i - 1].coordinate, t[i].coordinate) }
            if i % step == 0 { out.append((d, t[i].alt)) }
        }
        return out
    }
}
