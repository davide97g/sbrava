import Foundation
import CoreBluetooth
import Observation

/// Bluetooth LE heart-rate straps (standard Heart Rate service 0x180D, works with
/// Polar, Garmin HRM-Dual, Wahoo TICKR, Coros, most watches in broadcast mode).
@MainActor
@Observable
final class HeartRateMonitor: NSObject {
    static let shared = HeartRateMonitor()

    struct Device: Identifiable, Hashable { let id: UUID; let name: String; let rssi: Int }
    enum Status: Equatable { case off, unauthorized, idle, scanning, connecting(String), connected(String) }

    private(set) var status: Status = .idle
    private(set) var discovered: [Device] = []
    private(set) var bpm: Int?
    private(set) var lastBeat: Date?

    /// Paired strap, remembered across launches.
    var pairedID: UUID? {
        get { UserDefaults.standard.string(forKey: "hrPaired").flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "hrPaired") }
    }
    var pairedName: String? {
        get { UserDefaults.standard.string(forKey: "hrPairedName") }
        set { UserDefaults.standard.set(newValue, forKey: "hrPairedName") }
    }

    /// A reading is only trusted for a few seconds; a strap off the chest goes silent.
    var currentBPM: Int? {
        guard let bpm, let lastBeat, Date().timeIntervalSince(lastBeat) < 6 else { return nil }
        return bpm
    }

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var active: CBPeripheral?
    @ObservationIgnored private var wantConnection = false
    @ObservationIgnored private var wantScan = false

    nonisolated private static let hrService = CBUUID(string: "180D")
    nonisolated private static let hrMeasurement = CBUUID(string: "2A37")

    private func ensureCentral() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionRestoreIdentifierKey: "sbrava-hr"])
    }

    func startScan() {
        wantScan = true
        discovered = []
        ensureCentral()
        if central?.state == .poweredOn { beginScan() }
    }

    func stopScan() {
        wantScan = false
        central?.stopScan()
        if status == .scanning { status = .idle }
    }

    func pair(_ d: Device) {
        stopScan()
        pairedID = d.id
        pairedName = d.name
        connectPaired()
    }

    func forget() {
        disconnect()
        pairedID = nil
        pairedName = nil
    }

    /// Called when a recording starts: reconnects to the remembered strap if any.
    func connectPaired() {
        guard pairedID != nil else { return }
        wantConnection = true
        ensureCentral()
        if central?.state == .poweredOn { reconnect() }
    }

    func disconnect() {
        wantConnection = false
        if let active { central?.cancelPeripheralConnection(active) }
        active = nil
        bpm = nil
        status = .idle
    }

    private func beginScan() {
        status = .scanning
        central?.scanForPeripherals(withServices: [Self.hrService], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    private func reconnect() {
        guard let id = pairedID, let central else { return }
        let p = central.retrievePeripherals(withIdentifiers: [id]).first
            ?? central.retrieveConnectedPeripherals(withServices: [Self.hrService]).first { $0.identifier == id }
        guard let p else { beginScan(); return }
        active = p
        p.delegate = self
        status = .connecting(p.name ?? pairedName ?? "Fascia")
        central.connect(p, options: nil)
    }

    /// Heart Rate Measurement (0x2A37): flags bit0 = 16-bit value.
    nonisolated static func parse(_ data: Data) -> Int? {
        guard data.count >= 2 else { return nil }
        let flags = data[0]
        if flags & 0x01 == 0 { return Int(data[1]) }
        guard data.count >= 3 else { return nil }
        return Int(UInt16(data[1]) | UInt16(data[2]) << 8)
    }
}

extension HeartRateMonitor: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ c: CBCentralManager) {
        MainActor.assumeIsolated {
            switch c.state {
            case .poweredOn:
                if wantConnection { reconnect() } else if wantScan { beginScan() } else { status = .idle }
            case .unauthorized: status = .unauthorized
            default: status = .off
            }
        }
    }

    nonisolated func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {}

    nonisolated func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        MainActor.assumeIsolated {
            peripherals[p.identifier] = p
            let name = p.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "Fascia cardio"
            // Auto-reconnect path: we were scanning only to find the paired strap again.
            if wantConnection, p.identifier == pairedID {
                c.stopScan()
                active = p; p.delegate = self
                status = .connecting(name)
                c.connect(p, options: nil)
                return
            }
            let d = Device(id: p.identifier, name: name, rssi: rssi.intValue)
            if let i = discovered.firstIndex(where: { $0.id == d.id }) { discovered[i] = d } else { discovered.append(d) }
            discovered.sort { $0.rssi > $1.rssi }
        }
    }

    nonisolated func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        MainActor.assumeIsolated {
            status = .connected(p.name ?? pairedName ?? "Fascia")
            p.discoverServices([Self.hrService])
        }
    }

    nonisolated func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            bpm = nil
            if wantConnection { status = .connecting(p.name ?? "Fascia"); c.connect(p, options: nil) }  // pending connect never times out
            else { status = .idle }
        }
    }

    nonisolated func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated { if wantConnection { c.connect(p, options: nil) } }
    }

    nonisolated func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] where s.uuid == Self.hrService {
            p.discoverCharacteristics([Self.hrMeasurement], for: s)
        }
    }

    nonisolated func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] where ch.uuid == Self.hrMeasurement {
            p.setNotifyValue(true, for: ch)
        }
    }

    nonisolated func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let data = ch.value, let v = Self.parse(data), (25...250).contains(v) else { return }
        MainActor.assumeIsolated {
            bpm = v
            lastBeat = Date()
        }
    }
}
