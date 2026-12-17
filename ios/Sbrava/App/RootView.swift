import SwiftUI

enum AppTab: String, CaseIterable { case home, record, profile
    var label: String { switch self { case .home: "Home"; case .record: "Registra"; case .profile: "Tu" } }
    var icon: String { switch self { case .home: "square.grid.2x2"; case .record: "record.circle"; case .profile: "person.fill" } }
}

struct RootView: View {
    @State private var tab: AppTab = .home
    @State private var showRecorder = false
    @State private var showOnboarding = false
    @AppStorage("onboarded") private var onboarded = false
    private let session = RecordingSession.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            Palette.ink.ignoresSafeArea()
            Group {
                switch tab {
                case .home, .record: NavigationStack { HomeView(onRecord: { showRecorder = true }) }
                case .profile: NavigationStack { ProfileView() }
                }
            }
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 64) }

            if session.state == .recording || session.state == .paused {
                LiveRecordingBanner { showRecorder = true }
                    .padding(.horizontal, Space.m)
                    .padding(.bottom, 84)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            TabBar(selection: $tab) { showRecorder = true }
        }
        .animation(Motion.soft, value: session.state)
        .fullScreenCover(isPresented: $showRecorder) { RecordView() }
        .sheet(isPresented: $showOnboarding) {
            PermissionsView { onboarded = true; showOnboarding = false }
                .interactiveDismissDisabled()
        }
        .task { if !onboarded { showOnboarding = true } }
        .onChange(of: session.isProvisional) { _, provisional in
            if provisional { showRecorder = true }   // app open when auto-start fires: show it
        }
    }
}

private struct TabBar: View {
    @Binding var selection: AppTab
    let onRecord: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.home)
            Button(action: onRecord) {
                ZStack {
                    Circle().fill(Palette.lime).frame(width: 58, height: 58)
                    Image(systemName: "play.fill").font(.system(size: 22, weight: .heavy)).foregroundStyle(Palette.onLime)
                }
                .offset(y: -10)
            }
            .buttonStyle(PressableStyle())
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Registra attività")
            item(.profile)
        }
        .padding(.top, 10)
        .frame(height: 64)
        .background(Palette.ink.overlay(alignment: .top) { Rectangle().fill(Palette.stroke).frame(height: 1) }.ignoresSafeArea())
    }

    private func item(_ t: AppTab) -> some View {
        let on = selection == t
        return Button { withAnimation(Motion.snappy) { selection = t } } label: {
            VStack(spacing: 4) {
                Capsule().fill(on ? Palette.lime : .clear).frame(width: 28, height: 3)
                Image(systemName: t.icon).font(.system(size: 20, weight: .semibold))
                Text(t.label).font(.sbLabel)
            }
            .foregroundStyle(on ? Palette.lime : Palette.muted)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct LiveRecordingBanner: View {
    let session = RecordingSession.shared
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: session.sport.symbol).font(.system(size: 18, weight: .bold))
                    .frame(width: 40, height: 40).background(Palette.onLime.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(session.state == .paused ? "In pausa" : (session.isProvisional ? "\(session.sport.label) rilevata" : "Registrazione"))
                        .font(.sbLabel)
                    Text("\(Format.km(session.distance)) km  \(Format.duration(session.elapsed))")
                        .font(.metric(17)).contentTransition(.numericText())
                }
                Spacer()
                Image(systemName: "chevron.up").font(.system(size: 14, weight: .bold))
            }
            .foregroundStyle(Palette.onLime)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Palette.lime, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}
