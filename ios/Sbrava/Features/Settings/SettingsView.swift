import SwiftUI

struct SettingsView: View {
    @Bindable private var s = TrackingSettings.shared
    @AppStorage("athleteName") private var name = "Atleta"
    @AppStorage("athleteHandle") private var handle = "sbravatore"
    private let engine = LocationEngine.shared
    @Environment(\.modelContext) private var context
    @State private var importing = false
    @State private var importMessage: String?

    var body: some View {
        Form {
            Section("Profilo") {
                TextField("Nome", text: $name).textContentType(.name)
                TextField("Username", text: $handle).textInputAutocapitalization(.never).autocorrectionDisabled()
            }

            Section {
                Toggle("Avvio automatico", isOn: $s.autoDetectEnabled)
                if s.autoDetectEnabled {
                    Toggle("Corsa", isOn: $s.detectRun)
                    Toggle("Bici", isOn: $s.detectRide)
                    Toggle("Camminata", isOn: $s.detectWalk)
                    Toggle("Tieni se non rispondo", isOn: $s.keepUnconfirmed)
                }
            } header: {
                Text("Rilevamento")
            } footer: {
                Text("Quando acceleri a un'andatura da corsa o da bici, sbrava avvia la registrazione e ti chiede conferma. Velocità da auto, treno o moto vengono ignorate.")
            }

            Section {
                Stepper(value: $s.stationaryTimeoutMinutes, in: 5...60, step: 5) {
                    HStack {
                        Text("Chiudi dopo")
                        Spacer()
                        Text("\(s.stationaryTimeoutMinutes) min da fermo").foregroundStyle(Palette.muted).monospacedDigit()
                    }
                }
            } header: {
                Text("Durante l'attività")
            } footer: {
                Text("Se ti fermi la registrazione continua. Solo dopo questo tempo senza muoverti l'attività viene chiusa e salvata, tagliando la parte da fermo.")
            }

            Section {
                NavigationLink { SensorsView() } label: {
                    HStack {
                        Label("Fascia cardio", systemImage: "heart.fill")
                        Spacer()
                        Text(HeartRateMonitor.shared.pairedName ?? "Nessuna").foregroundStyle(Palette.muted)
                    }
                }
                Toggle("Avvisi vocali a ogni km", isOn: $s.voiceEnabled)
                Toggle("Allinea il percorso a strade e sentieri", isOn: $s.matchingEnabled)
                Toggle("Salva in Salute", isOn: $s.healthExport)
                    .onChange(of: s.healthExport) { _, on in
                        if on { Task { _ = await HealthExporter.shared.requestAuthorization() } }
                    }
                Stepper(value: $s.weightKg, in: 35...160, step: 1) {
                    HStack {
                        Text("Peso")
                        Spacer()
                        Text("\(Int(s.weightKg)) kg").foregroundStyle(Palette.muted).monospacedDigit()
                    }
                }
            } header: {
                Text("Sensori e salute")
            } footer: {
                Text("Il peso serve solo a stimare le calorie.")
            }

            Section {
                Button("Importa file GPX") { importing = true }
                if let importMessage { Text(importMessage).font(.sbCaption).foregroundStyle(Palette.muted) }
            } header: {
                Text("Importa")
            } footer: {
                Text("Da Strava, Garmin, Komoot o altre app. Ogni attività si esporta in GPX dal pulsante condividi.")
            }

            Section("Mappa") {
                Picker("Stile", selection: $s.mapStyleID) {
                    ForEach(MapStyle.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Sport predefinito", selection: $s.defaultSportRaw) {
                    ForEach(Sport.allCases) { Label($0.label, systemImage: $0.symbol).tag($0.rawValue) }
                }
                Toggle("Vibrazioni", isOn: $s.hapticsEnabled)
            }

            Section("Permessi") {
                permissionRow("Posizione", granted: engine.hasAlways,
                              detail: engine.hasAlways ? "Sempre" : (engine.canTrack ? "Solo in uso" : "Non concessa")) {
                    engine.canTrack ? engine.requestAlways() : engine.requestWhenInUse()
                }
                Button("Apri Impostazioni iOS") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }

            Section {
                Button("Carica attività demo") { DemoData.seed(into: context) }
                Button("Rimuovi attività demo", role: .destructive) { DemoData.remove(from: context) }
            } header: {
                Text("Demo")
            } footer: {
                Text("Circa 40 attività finte intorno a Milano per vedere il profilo pieno. Le registrazioni vere non vengono toccate.")
            }

            Section {
                Text("Mappe © OpenStreetMap contributors, tiles OpenFreeMap.").font(.sbCaption).foregroundStyle(Palette.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ink)
        .navigationTitle("Impostazioni")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.init(filenameExtension: "gpx") ?? .xml, .xml],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            var ok = 0
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let g = GPX.parse(data), let a = GPX.makeActivity(from: g) {
                    context.insert(a); ok += 1
                    MatchingService.shared.enqueue(a, context: context)
                }
            }
            try? context.save()
            importMessage = ok == urls.count ? "Importate \(ok) attività." : "Importate \(ok) su \(urls.count). Alcuni file non contengono un percorso."
        }
    }

    private func permissionRow(_ title: String, granted: Bool, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Palette.text)
                Spacer()
                Text(detail).foregroundStyle(granted ? Palette.lime : Palette.muted)
            }
        }
    }
}

/// First-run: explain why "Always" matters before iOS asks.
struct PermissionsView: View {
    let onDone: () -> Void
    @State private var step = 0
    private let engine = LocationEngine.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Spacer()
            Image(systemName: step == 0 ? "location.fill" : "figure.run.motion")
                .font(.system(size: 44, weight: .bold)).foregroundStyle(Palette.onLime)
                .frame(width: 88, height: 88).background(Palette.lime, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            Text(step == 0 ? "Parti. Al resto pensa sbrava." : "Un'ultima cosa")
                .font(.system(size: 32, weight: .heavy).width(.expanded)).foregroundStyle(Palette.text)
            Text(step == 0
                 ? "Con la posizione 'Sempre' sbrava si accorge quando inizi a correre o pedalare e registra anche a schermo spento. Ti chiede sempre conferma."
                 : "Movimento e notifiche servono per distinguere corsa, bici e auto, e per chiederti se tenere un'attività avviata da sola.")
                .font(.sbBody).foregroundStyle(Palette.muted)
            Spacer()
            PillButton(title: step == 0 ? "Consenti posizione" : "Consenti movimento e notifiche", icon: nil) {
                if step == 0 {
                    engine.canTrack ? engine.requestAlways() : engine.requestWhenInUse()
                    step = 1
                } else {
                    engine.requestMotion()
                    Task { await Notifications.requestAuthorization(); engine.requestAlways(); onDone() }
                }
            }
            .frame(maxWidth: .infinity)
            Button("Più tardi") { onDone() }
                .font(.sbHeadline).foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(Space.l)
        .background(Palette.ink)
    }
}
