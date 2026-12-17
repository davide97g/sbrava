import SwiftUI

struct SensorsView: View {
    private let hr = HeartRateMonitor.shared

    var body: some View {
        List {
            Section {
                HStack {
                    Image(systemName: "heart.fill").foregroundStyle(Palette.danger)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hr.pairedName ?? "Nessuna fascia associata").foregroundStyle(Palette.text)
                        Text(statusText).font(.sbCaption).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    if let bpm = hr.currentBPM {
                        Text("\(bpm) bpm").font(.metric(17)).foregroundStyle(Palette.lime)
                    }
                }
                if hr.pairedID != nil {
                    Button("Prova connessione") { hr.connectPaired() }
                    Button("Dimentica", role: .destructive) { hr.forget() }
                }
            } header: { Text("Fascia cardio") }

            Section {
                if hr.discovered.isEmpty {
                    HStack(spacing: 10) {
                        if hr.status == .scanning { ProgressView() }
                        Text(hr.status == .scanning ? "Indossa la fascia e inumidisci gli elettrodi…" : "Premi Cerca per trovare la fascia.")
                            .foregroundStyle(Palette.muted)
                    }
                }
                ForEach(hr.discovered) { d in
                    Button { hr.pair(d) } label: {
                        HStack {
                            Text(d.name).foregroundStyle(Palette.text)
                            Spacer()
                            Image(systemName: d.rssi > -70 ? "wifi" : "wifi.exclamationmark").foregroundStyle(Palette.muted)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Dispositivi vicini")
                    Spacer()
                    Button(hr.status == .scanning ? "Stop" : "Cerca") {
                        hr.status == .scanning ? hr.stopScan() : hr.startScan()
                    }
                    .font(.sbLabel)
                }
            } footer: {
                Text("Funziona con qualsiasi fascia Bluetooth standard (Polar, Garmin, Wahoo, Coros). Durante la registrazione sbrava si ricollega da sola.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ink)
        .navigationTitle("Sensori")
        .onDisappear { hr.stopScan() }
    }

    private var statusText: String {
        switch hr.status {
        case .off: "Bluetooth spento"
        case .unauthorized: "Permesso Bluetooth negato"
        case .idle: hr.pairedID == nil ? "Non associata" : "Si collega quando registri"
        case .scanning: "Ricerca in corso"
        case .connecting(let n): "Connessione a \(n)…"
        case .connected(let n): "Collegata: \(n)"
        }
    }
}
