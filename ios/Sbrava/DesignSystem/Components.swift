import SwiftUI

struct Card<Content: View>: View {
    var padding: CGFloat = Space.m
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Palette.stroke))
    }
}

/// Press feedback: slight scale, no layout shift.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

struct PillButton: View {
    enum Kind { case primary, secondary, danger }
    let title: String
    var icon: String?
    var kind: Kind = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .bold)) }
                Text(title).font(.sbHeadline)
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .foregroundStyle(fg)
            .background(bg, in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }

    private var fg: Color {
        switch kind { case .primary: Palette.onLime; case .secondary: Palette.text; case .danger: Palette.text }
    }
    private var bg: Color {
        switch kind { case .primary: Palette.lime; case .secondary: Palette.surfaceHi; case .danger: Palette.danger }
    }
}

/// Small glass-ish chip used on top of the map.
struct MapChip<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .font(.sbLabel)
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.stroke))
            .environment(\.colorScheme, .dark)
    }
}

struct StatBlock: View {
    let value: String
    let unit: String?
    let label: String
    var size: CGFloat = 28
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.metric(size)).foregroundStyle(Palette.text)
                    .contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let unit { Text(unit).font(.sbCaption).foregroundStyle(Palette.muted) }
            }
            Text(label).font(.sbCaption).foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Mon..Sun strip with activity dots, today outlined in lime (lifted from the reference).
struct WeekStrip: View {
    let activeDays: [Date: Int]   // startOfDay -> activity count
    var today = Date()

    var body: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let day = cal.date(byAdding: .day, value: i, to: start)!
                let count = activeDays[cal.startOfDay(for: day)] ?? 0
                let isToday = cal.isDate(day, inSameDayAs: today)
                VStack(spacing: 8) {
                    HStack(spacing: 3) {
                        ForEach(0..<max(1, min(count, 3)), id: \.self) { _ in
                            Circle().frame(width: 5, height: 5)
                                .foregroundStyle(count > 0 ? Palette.lime : Palette.faint)
                        }
                    }
                    .frame(height: 6)
                    Text(day.formatted(.dateTime.weekday(.abbreviated)).capitalized)
                        .font(.sbCaption).foregroundStyle(Palette.muted)
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
                .frame(maxWidth: .infinity, minHeight: 84)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .overlay {
                    if isToday {
                        RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                            .strokeBorder(Palette.lime, lineWidth: 1.5)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide).day())), \(count) attività")
            }
        }
    }
}

/// Lightweight route thumbnail drawn from coordinates (no map tiles, cheap in lists).
struct RouteThumbnail: View {
    let points: [CGPoint]   // already projected, any scale
    var lineWidth: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            let path = Self.fit(points, in: geo.size.insetBy(8))
            ZStack {
                path.stroke(Palette.onLime.opacity(0.9), style: .init(lineWidth: lineWidth + 3, lineCap: .round, lineJoin: .round))
                path.stroke(Palette.lime, style: .init(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
            .offset(x: 8, y: 8)
        }
        .accessibilityHidden(true)
    }

    static func fit(_ pts: [CGPoint], in size: CGSize) -> Path {
        guard pts.count > 1 else { return Path() }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
        let w = max(maxX - minX, 1), h = max(maxY - minY, 1)
        let s = min(size.width / w, size.height / h)
        let ox = (size.width - w * s) / 2, oy = (size.height - h * s) / 2
        var p = Path()
        for (i, pt) in pts.enumerated() {
            // y flipped: north up
            let q = CGPoint(x: ox + (pt.x - minX) * s, y: oy + (maxY - pt.y) * s)
            i == 0 ? p.move(to: q) : p.addLine(to: q)
        }
        return p
    }
}

private extension CGSize {
    func insetBy(_ d: CGFloat) -> CGSize { CGSize(width: max(0, width - 2 * d), height: max(0, height - 2 * d)) }
}
