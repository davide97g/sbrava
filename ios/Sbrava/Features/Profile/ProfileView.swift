import SwiftUI
import SwiftData

struct ProfileView: View {
    @Query(sort: \Activity.startDate, order: .reverse) private var activities: [Activity]
    @AppStorage("athleteName") private var name = "Atleta"
    @AppStorage("athleteHandle") private var handle = "sbravatore"

    var body: some View {
        let p = AthleteProgress(activities: activities)
        ScrollView {
            VStack(spacing: Space.l) {
                HStack {
                    Spacer()
                    NavigationLink { SettingsView() } label: {
                        Image(systemName: "gearshape.fill").font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Palette.text).frame(width: 44, height: 44)
                            .background(Palette.surface, in: Circle())
                    }
                    .accessibilityLabel("Impostazioni")
                }

                VStack(spacing: 10) {
                    LevelRing(progress: p.levelProgress) {
                        Image(systemName: "figure.run")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundStyle(Palette.onLime)
                            .frame(width: 96, height: 96)
                            .background(Palette.lime, in: Circle())
                    }
                    Text(name).font(.system(size: 30, weight: .bold).width(.expanded)).foregroundStyle(Palette.text)
                    Text("@\(handle)").font(.sbBody).foregroundStyle(Palette.muted)
                }

                HStack(spacing: 0) {
                    headline(icon: "map.fill", value: Format.km(p.totalDistance, digits: 0), label: "Km totali")
                    divider
                    headline(icon: "checkmark.seal.fill", value: "\(p.level)", label: "Livello")
                    divider
                    headline(icon: "flame.fill", value: "\(p.streakDays)", label: "Giorni di fila")
                }

                WeekStrip(activeDays: p.activeDays)

                HStack(spacing: 12) {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "trophy.fill").foregroundStyle(Palette.lime)
                            StatBlock(value: "\(p.totalActivities)", unit: nil, label: "Attività", size: 26)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "mountain.2.fill").foregroundStyle(Palette.lime)
                            StatBlock(value: Format.metres(activities.reduce(0) { $0 + $1.elevationGain }), unit: "m", label: "Dislivello", size: 26)
                        }
                    }
                }

                personalBests
            }
            .padding(.horizontal, Space.m)
            .padding(.bottom, Space.xl)
        }
        .scrollIndicators(.hidden)
        .background(Palette.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var divider: some View { Rectangle().fill(Palette.stroke).frame(width: 1, height: 36) }

    private func headline(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundStyle(Palette.lime)
                Text(value).font(.metric(22)).foregroundStyle(Palette.text)
            }
            Text(label).font(.sbCaption).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var personalBests: some View {
        let runs = activities.filter { $0.sport == .run }
        let longest = runs.max { $0.distance < $1.distance }
        let fastest = runs.filter { $0.distance >= 1000 }.min { $0.averagePace < $1.averagePace }
        if longest != nil || fastest != nil {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Record personali").font(.sbHeadline).foregroundStyle(Palette.text)
                    if let longest {
                        pbRow("Corsa più lunga", Format.km(longest.distance) + " km", longest.startDate)
                    }
                    if let fastest {
                        pbRow("Passo medio migliore", Format.pace(fastest.averagePace) + "/km", fastest.startDate)
                    }
                }
            }
        }
    }

    private func pbRow(_ title: String, _ value: String, _ date: Date) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.sbBody).foregroundStyle(Palette.text)
                Text(date.formatted(date: .abbreviated, time: .omitted)).font(.sbCaption).foregroundStyle(Palette.muted)
            }
            Spacer()
            Text(value).font(.metric(18)).foregroundStyle(Palette.lime)
        }
    }
}

/// Dashed lime ring (reference avatar treatment) whose solid arc is level progress.
struct LevelRing<Content: View>: View {
    let progress: Double
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Circle().stroke(Palette.lime.opacity(0.35), style: .init(lineWidth: 3, dash: [6, 6]))
            Circle().trim(from: 0, to: progress)
                .stroke(Palette.lime, style: .init(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content
        }
        .frame(width: 116, height: 116)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avanzamento livello \(Int(progress * 100)) per cento")
    }
}
