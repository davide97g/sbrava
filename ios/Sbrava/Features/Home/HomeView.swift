import SwiftUI
import SwiftData

struct HomeView: View {
    let onRecord: () -> Void
    @Query(sort: \Activity.startDate, order: .reverse) private var activities: [Activity]

    var body: some View {
        let progress = AthleteProgress(activities: activities)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                header
                WeekStrip(activeDays: progress.activeDays)
                HStack(spacing: 12) {
                    weekCard(progress.weekDistance(of: activities))
                    streakCard(progress.streakDays)
                }
                AutoDetectStatusCard()

                if activities.isEmpty {
                    emptyState
                } else {
                    Text("Le tue attività").font(.sbTitle).foregroundStyle(Palette.text).padding(.top, Space.s)
                    LazyVStack(spacing: 12) {
                        ForEach(activities) { a in
                            NavigationLink(value: a.id) { ActivityRow(activity: a) }
                                .buttonStyle(PressableStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, Space.m)
            .padding(.bottom, Space.xl)
        }
        .scrollIndicators(.hidden)
        .background(Palette.ink)
        .navigationDestination(for: UUID.self) { id in
            if let a = activities.first(where: { $0.id == id }) { ActivityDetailView(activity: a) }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack {
            Text("sbrava").font(.system(size: 30, weight: .black).width(.expanded)).foregroundStyle(Palette.text)
            Spacer()
            NavigationLink { SettingsView() } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(width: 44, height: 44)
                    .background(Palette.surface, in: Circle())
            }
            .accessibilityLabel("Impostazioni")
        }
        .padding(.top, Space.s)
    }

    private func weekCard(_ meters: Double) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "chart.bar.fill").foregroundStyle(Palette.lime)
                StatBlock(value: Format.km(meters, digits: 1), unit: "km", label: "Questa settimana", size: 26)
            }
        }
    }

    private func streakCard(_ days: Int) -> some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: [Palette.limeDeep.opacity(0.55), Palette.surface], startPoint: .bottomTrailing, endPoint: .topLeading)
            Image(systemName: "flame.fill")
                .font(.system(size: 72, weight: .black))
                .foregroundStyle(Palette.lime.opacity(0.85))
                .offset(x: 10, y: 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(days > 0 ? "Continua così" : "Inizia la serie").font(.sbHeadline).foregroundStyle(Palette.text)
                Text(days == 1 ? "1 giorno di fila" : "\(days) giorni di fila").font(.sbCaption).foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
            }
            .padding(Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, minHeight: 112)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Palette.stroke))
    }

    private var emptyState: some View {
        Card(padding: Space.l) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "figure.run").font(.system(size: 34, weight: .bold)).foregroundStyle(Palette.lime)
                Text("Nessuna attività, ancora").font(.sbTitle).foregroundStyle(Palette.text)
                Text("Premi il pulsante verde, oppure esci a correre: sbrava si accorge da sola quando parti.")
                    .font(.sbBody).foregroundStyle(Palette.muted)
                PillButton(title: "Registra ora", icon: "play.fill", action: onRecord).padding(.top, 4)
            }
        }
        .padding(.top, Space.s)
    }
}

struct ActivityRow: View {
    let activity: Activity
    var body: some View {
        Card(padding: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: activity.sport.symbol)
                        Text(activity.startDate.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))
                        if activity.autoDetected {
                            Image(systemName: "sparkles").foregroundStyle(Palette.lime)
                                .accessibilityLabel("Avviata in automatico")
                        }
                    }
                    .font(.sbCaption).foregroundStyle(Palette.muted)
                    Text(activity.title).font(.sbHeadline).foregroundStyle(Palette.text).lineLimit(1)
                    HStack(spacing: 18) {
                        StatBlock(value: Format.km(activity.distance), unit: "km", label: "Distanza", size: 16)
                        if activity.sport.showsPace {
                            StatBlock(value: Format.pace(activity.averagePace), unit: nil, label: "Passo", size: 16)
                        } else {
                            StatBlock(value: Format.kmh(activity.averageSpeed), unit: "km/h", label: "Media", size: 16)
                        }
                        StatBlock(value: Format.duration(activity.movingTime), unit: nil, label: "Tempo", size: 16)
                    }
                }
                .padding(Space.m)
                Spacer(minLength: 0)
                RouteThumbnail(points: activity.thumbnailPoints)
                    .frame(width: 92, height: 92)
                    .background(Palette.surfaceHi, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    .padding(.trailing, 12)
            }
        }
    }
}

/// Shows whether hands-free start is armed, and nudges for the missing permission.
struct AutoDetectStatusCard: View {
    private let engine = LocationEngine.shared
    private let settings = TrackingSettings.shared
    private let coordinator = AutoDetectCoordinator.shared

    var body: some View {
        let armed = settings.autoDetectEnabled && engine.hasAlways
        Card {
            HStack(spacing: 12) {
                Image(systemName: armed ? "sensor.tag.radiowaves.forward.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(armed ? Palette.lime : Palette.danger)
                    .frame(width: 40, height: 40)
                    .background(Palette.surfaceHi, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(armed ? "Avvio automatico attivo" : "Avvio automatico in pausa").font(.sbHeadline).foregroundStyle(Palette.text)
                    Text(armed
                         ? "Parti a correre o pedalare: la registrazione inizia da sola."
                         : (settings.autoDetectEnabled ? "Serve la posizione 'Sempre' per accorgersi di te a schermo spento." : "Disattivato nelle impostazioni."))
                        .font(.sbCaption).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                if settings.autoDetectEnabled && !engine.hasAlways {
                    Button("Consenti") { engine.requestAlways() }
                        .font(.sbLabel).foregroundStyle(Palette.onLime)
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(Palette.lime, in: Capsule())
                }
            }
        }
    }
}
