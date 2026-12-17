import SwiftUI
import WidgetKit
import ActivityKit

private let lime = Color(.sRGB, red: 0.776, green: 0.957, blue: 0.196)
private let ink = Color(.sRGB, red: 0.047, green: 0.051, blue: 0.043)
private let muted = Color(.sRGB, red: 0.545, green: 0.553, blue: 0.525)

@main
struct SbravaWidgetsBundle: WidgetBundle {
    var body: some Widget { RecordingLiveActivity() }
}

struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingAttributes.self) { ctx in
            LockScreenView(attrs: ctx.attributes, state: ctx.state)
                .activityBackgroundTint(ink)
                .activitySystemActionForegroundColor(lime)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(ctx.state.isProvisional ? "Rilevata" : ctx.attributes.sportLabel, systemImage: ctx.attributes.sportSymbol)
                        .font(.caption.weight(.semibold)).foregroundStyle(lime)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(km(ctx.state.distance) + " km").font(.headline.monospacedDigit().width(.expanded))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        timer(ctx.state).font(.system(size: 34, weight: .heavy).width(.expanded).monospacedDigit())
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text(pace(ctx.state.paceSecondsPerKm)).font(.title3.weight(.bold).monospacedDigit())
                            Text("passo").font(.caption2).foregroundStyle(muted)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: ctx.attributes.sportSymbol).foregroundStyle(lime)
            } compactTrailing: {
                timer(ctx.state).monospacedDigit().frame(maxWidth: 56).foregroundStyle(lime)
            } minimal: {
                Image(systemName: ctx.attributes.sportSymbol).foregroundStyle(lime)
            }
            .keylineTint(lime)
        }
    }
}

private struct LockScreenView: View {
    let attrs: RecordingAttributes
    let state: RecordingAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: attrs.sportSymbol).foregroundStyle(ink)
                    .frame(width: 28, height: 28).background(lime, in: Circle())
                Text(headline).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Spacer()
                Text("sbrava").font(.caption.weight(.black).width(.expanded)).foregroundStyle(lime)
            }
            HStack(alignment: .lastTextBaseline) {
                timer(state).font(.system(size: 40, weight: .heavy).width(.expanded).monospacedDigit()).foregroundStyle(.white)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(km(state.distance) + " km").font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                    Text(pace(state.paceSecondsPerKm) + " /km").font(.footnote.monospacedDigit()).foregroundStyle(muted)
                }
            }
        }
        .padding(16)
    }

    private var headline: String {
        if state.isProvisional { return "\(attrs.sportLabel) rilevata: tieni o scarta dall'app" }
        if state.isPaused { return "In pausa" }
        if state.stoppedForMinutes > 0 { return "Fermo da \(state.stoppedForMinutes) min" }
        return "\(attrs.sportLabel) in corso"
    }
}

@ViewBuilder
private func timer(_ s: RecordingAttributes.ContentState) -> some View {
    if s.isPaused {
        Text(Duration.seconds(Date().timeIntervalSince(s.timerStart)).formatted(.time(pattern: .minuteSecond)))
    } else {
        Text(timerInterval: s.timerStart...Date.distantFuture, countsDown: false)
    }
}

private func km(_ m: Double) -> String { String(format: "%.2f", m / 1000) }
private func pace(_ s: Double) -> String {
    guard s > 0, s < 3600 else { return "-'--\"" }
    let i = Int(s.rounded()); return String(format: "%d'%02d\"", i / 60, i % 60)
}
