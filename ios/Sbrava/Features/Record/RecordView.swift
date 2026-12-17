import SwiftUI

struct RecordView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var sport: Sport = TrackingSettings.shared.defaultSport
    @State private var finished: Activity?
    private let session = RecordingSession.shared
    private let engine = LocationEngine.shared

    private var active: Bool { session.state == .recording || session.state == .paused }

    var body: some View {
        ZStack(alignment: .top) {
            TrailMapView(route: session.drawnRoute, followsUser: true)
                .ignoresSafeArea()

            // Soft scrim so chips stay legible on bright styles.
            LinearGradient(colors: [Palette.ink.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 160).ignoresSafeArea().allowsHitTesting(false)

            VStack(spacing: 10) {
                topBar
                if session.isProvisional { provisionalBanner.transition(.move(edge: .top).combined(with: .opacity)) }
                if let left = session.autoStopIn, session.stillFor >= 60, session.state == .recording {
                    MapChip {
                        Label("Fermo da \(Int(session.stillFor / 60)) min. Chiudo tra \(Int(ceil(left / 60))) min",
                              systemImage: "hourglass")
                    }
                    .transition(.opacity)
                }
                Spacer()
                panel
            }
            .padding(.horizontal, Space.m)
        }
        .background(Palette.ink)
        .animation(Motion.soft, value: session.isProvisional)
        .animation(Motion.soft, value: session.state)
        .onAppear {
            if !engine.canTrack { engine.requestWhenInUse() }
            if active { sport = session.sport }
        }
        .sheet(item: $finished, onDismiss: { session.reset(); dismiss() }) { a in
            NavigationStack { ActivityDetailView(activity: a, isSummary: true) }
                .presentationDetents([.large])
        }
    }

    // MARK: top

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                MapChip { Image(systemName: "chevron.down").font(.system(size: 15, weight: .bold)) }
                    .frame(minWidth: 44)
            }
            .accessibilityLabel("Riduci")

            Spacer()
            gpsChip
            if !active {
                Menu {
                    Picker("Sport", selection: $sport) {
                        ForEach(Sport.allCases) { s in Label(s.label, systemImage: s.symbol).tag(s) }
                    }
                } label: {
                    MapChip { Label(sport.label, systemImage: sport.symbol) }
                }
            } else {
                MapChip { Label(session.sport.label, systemImage: session.sport.symbol) }
            }
        }
        .padding(.top, Space.s)
    }

    private var gpsChip: some View {
        let acc = session.gpsAccuracy ?? engine.lastLocation?.horizontalAccuracy
        let (text, color): (String, Color) = {
            guard let acc, acc >= 0 else { return ("GPS…", Palette.muted) }
            if acc <= 8 { return ("GPS ottimo", Palette.lime) }
            if acc <= 20 { return ("GPS buono", Palette.lime.opacity(0.7)) }
            return ("GPS debole", Palette.danger)
        }()
        return MapChip {
            HStack(spacing: 6) {
                Image(systemName: "location.fill").foregroundStyle(color)
                Text(text)
            }
        }
        .accessibilityLabel("Segnale \(text)")
    }

    private var provisionalBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.onLime)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(session.sport.label) rilevata").font(.sbHeadline)
                Text("Registro dalle \(session.startDate?.formatted(date: .omitted, time: .shortened) ?? "")")
                    .font(.sbCaption).opacity(0.75)
            }
            .foregroundStyle(Palette.onLime)
            Spacer()
            Button("Scarta") { AutoDetectCoordinator.shared.userRejected(); dismiss() }
                .font(.sbLabel).foregroundStyle(Palette.text)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(Palette.onLime, in: Capsule())
            Button("Tieni") { session.confirm() }
                .font(.sbLabel).foregroundStyle(Palette.onLime)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(Palette.onLime.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(Palette.onLime.opacity(0.4)))
        }
        .padding(12)
        .background(Palette.lime, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: bottom panel

    private var panel: some View {
        VStack(spacing: Space.m) {
            VStack(spacing: 2) {
                Text(Format.duration(session.elapsed))
                    .font(.metric(64))
                    .foregroundStyle(session.state == .paused ? Palette.muted : Palette.text)
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(session.state == .paused ? "In pausa" : "Tempo").font(.sbCaption).foregroundStyle(Palette.muted)
            }
            .accessibilityElement(children: .combine)

            HStack {
                StatBlock(value: Format.km(session.distance), unit: "km", label: "Distanza", size: 30)
                Spacer()
                if (active ? session.sport : sport).showsPace {
                    StatBlock(value: Format.pace(speed: session.currentSpeed), unit: "/km", label: "Passo", size: 30)
                } else {
                    StatBlock(value: Format.kmh(session.currentSpeed), unit: "km/h", label: "Velocità", size: 30)
                }
                Spacer()
                StatBlock(value: Format.metres(session.elevationGain), unit: "m", label: "Dislivello", size: 30)
            }

            if let bpm = HeartRateMonitor.shared.currentBPM {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill").foregroundStyle(Palette.danger)
                        .symbolEffect(.pulse, options: .repeating)
                    Text("\(bpm)").font(.metric(22)).foregroundStyle(Palette.text).contentTransition(.numericText())
                    Text("bpm").font(.sbCaption).foregroundStyle(Palette.muted)
                    Spacer()
                }
                .accessibilityElement(children: .combine)
            }

            controls.padding(.top, 4)
        }
        .padding(Space.l)
        .background(Palette.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(Palette.stroke))
        .padding(.bottom, Space.s)
    }

    @ViewBuilder private var controls: some View {
        switch session.state {
        case .idle, .finished:
            Button {
                session.start(sport: sport)
            } label: {
                Text("Avvia")
                    .font(.system(size: 20, weight: .heavy).width(.expanded))
                    .foregroundStyle(Palette.onLime)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(Palette.lime, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .disabled(!engine.canTrack)
            .opacity(engine.canTrack ? 1 : 0.45)
        case .recording:
            HStack(spacing: 12) {
                roundButton("pause.fill", label: "Pausa", fill: Palette.surfaceHi, fg: Palette.text) { session.pause() }
                HoldToFinish { finished = session.finish() }
            }
        case .paused:
            HStack(spacing: 12) {
                roundButton("play.fill", label: "Riprendi", fill: Palette.lime, fg: Palette.onLime) { session.resume() }
                HoldToFinish { finished = session.finish() }
            }
        }
    }

    private func roundButton(_ icon: String, label: String, fill: Color, fg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 22, weight: .heavy)).foregroundStyle(fg)
                .frame(width: 64, height: 64).background(fill, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

/// Finishing is destructive-ish (ends the session): require a 0.8 s hold, with a filling ring.
private struct HoldToFinish: View {
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var holding = false

    var body: some View {
        ZStack {
            Capsule().fill(Palette.surfaceHi)
            GeometryReader { g in
                Capsule().fill(Palette.danger).frame(width: g.size.width * progress)
            }
            .clipShape(Capsule())
            Label(holding ? "Tieni premuto…" : "Tieni per terminare", systemImage: "stop.fill")
                .font(.sbHeadline).foregroundStyle(Palette.text)
        }
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: 0.8, maximumDistance: 40) {
            Haptics.success()
            action()
        } onPressingChanged: { pressing in
            holding = pressing
            withAnimation(pressing ? .linear(duration: 0.8) : Motion.snappy) { progress = pressing ? 1 : 0 }
        }
        .accessibilityElement()
        .accessibilityLabel("Termina attività")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}
