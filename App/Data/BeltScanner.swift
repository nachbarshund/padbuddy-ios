import CoreBluetooth
import Observation

/// Searches for the treadmill, connects, listens and passes on commands. Nothing here starts the belt by itself:
/// `startBelt` is only called after a tap and a confirmation. Bluetooth calls back on the main queue.
@Observable
final class BeltScanner: NSObject {
    enum Phase: Equatable {
        case idle, searching, connecting, reading, connected
        case ended(String)
    }

    struct Device: Identifiable, Equatable {
        var id: UUID
        var name: String?
        var services: [String]
        var companyID: String?
        /// The strongest signal so far, 0 to 3, so the list settles instead of jumping.
        var signal: Int
        var order: Int
        var looksLikeBelt: Bool { BeltProtocol.looksLikeBelt(name: name, services: services) }
    }

    private(set) var phase = Phase.idle
    private(set) var bluetooth = CBManagerState.unknown
    private(set) var devices: [Device] = []
    private(set) var report: BeltReport?
    private(set) var isExample = false
    private(set) var control = BeltControl()
    /// The treadmill takes commands and its answers arrive.
    private(set) var canControl = false

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var current: CBPeripheral?
    @ObservationIgnored private var openServices = 0
    @ObservationIgnored private var timeout: Timer?
    @ObservationIgnored private var controlPoint: CBCharacteristic?
    @ObservationIgnored private var answerTimeout: Timer?
    @ObservationIgnored private var silence: Timer?

    /// Likely treadmills first, then the closest.
    var sortedDevices: [Device] {
        devices.sorted {
            if $0.looksLikeBelt != $1.looksLikeBelt { return $0.looksLikeBelt }
            if $0.signal != $1.signal { return $0.signal > $1.signal }
            return $0.order < $1.order
        }
    }

    /// The first call makes iOS ask for permission.
    func search() {
        guard !isExample else { return }
        disconnect()
        report = nil
        devices = []
        peripherals = [:]
        phase = .searching
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        } else {
            scan()
        }
    }

    func connect(_ device: Device) {
        guard let central, let peripheral = peripherals[device.id], phase == .searching else { return }
        central.stopScan()
        current = peripheral
        peripheral.delegate = self
        report = BeltReport(name: device.name ?? "ohne Namen", start: .now, advertisedServices: device.services, companyID: device.companyID)
        phase = .connecting
        // iOS itself would try forever.
        limit(15, message: "Das Gerät hat nicht geantwortet. Schließ die App des Herstellers, geh näher heran und versuch es noch einmal.")
        central.connect(peripheral)
    }

    /// Ends the connection and keeps the report.
    func disconnect() {
        end("Verbindung getrennt.")
    }

    func stop() {
        central?.stopScan()
        disconnect()
        if phase == .searching { phase = .idle }
    }

    func note(_ text: String) {
        report?.note(text)
    }

    // MARK: Commands

    func startBelt() {
        guard canControl, let lowest = report?.speedRange?.lowerBound else { return }
        send(control.start(lowest: lowest))
    }

    func stopBelt() { send(control.stop()) }

    func setSpeed(_ speed: Double) {
        guard report?.speedRange?.contains(speed) == true else { return }
        send(control.setSpeed(speed))
    }

    private func send(_ command: BeltControl.Command?) {
        if control.inFlight == nil { answerTimeout?.invalidate() }
        guard let command, let current, let controlPoint else { return }
        report?.note("GESENDET \(command.text): \(BeltReport.describe(command.data, id: "2AD9"))")
        current.writeValue(command.data, for: controlPoint, type: .withResponse)
        answerTimeout?.invalidate()
        answerTimeout = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.report?.note("Keine Antwort")
            self.send(self.control.timeout())
        }
    }

    // MARK: Search and connection

    private func scan() {
        guard let central, central.state == .poweredOn, phase == .searching else { return }
        // A device that another app is connected to no longer announces itself.
        for peripheral in central.retrieveConnectedPeripherals(withServices: ["1826", "FE00", "FFF0"].map { CBUUID(string: $0) }) {
            found(peripheral, name: peripheral.name, services: [], companyID: nil, signal: 3)
        }
        // No filter: a belt with its own protocol would stay invisible.
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func found(_ peripheral: CBPeripheral, name: String?, services: [String], companyID: String?, signal: Int) {
        peripherals[peripheral.identifier] = peripheral
        guard let index = devices.firstIndex(where: { $0.id == peripheral.identifier }) else {
            devices.append(Device(id: peripheral.identifier, name: name, services: services, companyID: companyID, signal: signal, order: devices.count))
            return
        }
        var device = devices[index]
        device.name = name ?? device.name
        device.services += services.filter { !device.services.contains($0) }
        device.companyID = companyID ?? device.companyID
        device.signal = max(signal, device.signal)
        // Announcements come many times a second, most of them bring nothing new.
        if device != devices[index] { devices[index] = device }
    }

    private func limit(_ seconds: Double, message: String) {
        timeout?.invalidate()
        timeout = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.end(message) }
    }

    private func end(_ message: String) {
        timeout?.invalidate()
        timeout = nil
        guard let peripheral = current else { return }
        let message = control.isMoving ? "\(message) Das Band läuft vielleicht noch. Stopp es mit der Fernbedienung." : message
        answerTimeout?.invalidate()
        silence?.invalidate()
        controlPoint = nil
        canControl = false
        control = BeltControl()
        current = nil
        report?.note(message)
        central?.cancelPeripheralConnection(peripheral)
        phase = .ended(message)
    }

    private func finishReading() {
        guard phase == .reading, openServices == 0 else { return }
        timeout?.invalidate()
        timeout = nil
        phase = .connected
    }
}

extension BeltScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetooth = central.state
        if central.state == .poweredOn { scan() } else { end("Bluetooth ist nicht mehr verfügbar.") }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard phase == .searching else { return }
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map(\.shortID)
        let company = (advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data).flatMap { data -> String? in
            let bytes = [UInt8](data.prefix(2))
            return bytes.count == 2 ? String(format: "%02X%02X", bytes[1], bytes[0]) : nil
        }
        // 127 means that the signal is not known.
        let strength = rssi.intValue == 127 ? -100 : rssi.intValue
        let signal = strength > -60 ? 3 : strength > -75 ? 2 : strength > -90 ? 1 : 0
        found(peripheral, name: advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name, services: services, companyID: company, signal: signal)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral === current else { return }
        phase = .reading
        report?.start = .now
        report?.note("Verbunden")
        limit(30, message: "Das Gerät hat seine Dienste nicht vollständig gezeigt.")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === current else { return }
        end("Verbinden fehlgeschlagen. \(error?.localizedDescription ?? "")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === current else { return }
        end("Das Gerät hat die Verbindung beendet. \(error?.localizedDescription ?? "")")
    }
}

extension BeltScanner: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === current else { return }
        if let error { return end("Die Dienste waren nicht lesbar. \(error.localizedDescription)") }
        let services = peripheral.services ?? []
        openServices = services.count
        services.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
        finishReading()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === current else { return }
        let characteristics = service.characteristics ?? []
        report?.services.append(.init(id: service.uuid.shortID, characteristics: characteristics.map {
            .init(id: $0.uuid.shortID, properties: $0.properties.names)
        }))
        if let error { report?.note("\(service.uuid.shortID): \(error.localizedDescription)") }
        for characteristic in characteristics {
            let id = characteristic.uuid.shortID
            if characteristic.properties.contains(.read), !BeltProtocol.privateIDs.contains(id) { peripheral.readValue(for: characteristic) }
            if id == "2AD9" { controlPoint = characteristic }
            if !characteristic.properties.isDisjoint(with: [.notify, .indicate]) { peripheral.setNotifyValue(true, for: characteristic) }
        }
        openServices -= 1
        finishReading()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === current, let service = characteristic.service?.uuid.shortID else { return }
        let id = characteristic.uuid.shortID
        if let error {
            report?.fail(error.localizedDescription, service: service, characteristic: id)
        } else if let value = characteristic.value {
            report?.receive(value, service: service, characteristic: id)
            switch id {
            case "2ACD":
                silence?.invalidate()
                silence = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in self?.control.fellSilent() }
                if let speed = TreadmillData(value)?.speed { send(control.received(speed: speed)) }
            case "2AD9": send(control.answer(value))
            case "2ADA": control.received(status: value)
            default: break
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === current, let error else { return }
        report?.note("Senden fehlgeschlagen: \(error.localizedDescription)")
        send(control.timeout())
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === current, let service = characteristic.service?.uuid.shortID else { return }
        if characteristic === controlPoint { canControl = characteristic.isNotifying }
        guard let error else { return }
        report?.fail(error.localizedDescription, service: service, characteristic: characteristic.uuid.shortID)
    }
}

private extension CBUUID {
    var shortID: String { BeltProtocol.shortID(uuidString) }
}

private extension CBCharacteristicProperties {
    var names: [String] {
        [(.read, "lesen"), (.write, "schreiben"), (.writeWithoutResponse, "schreiben ohne Antwort"), (.notify, "melden"), (.indicate, "melden mit Antwort")]
            .filter { (item: (CBCharacteristicProperties, String)) in contains(item.0) }
            .map(\.1)
    }
}

extension BeltScanner {
    /// Made-up devices for pictures, because the simulator has no Bluetooth.
    static func example(connected: Bool) -> BeltScanner {
        let scanner = BeltScanner()
        scanner.isExample = true
        scanner.bluetooth = .poweredOn
        scanner.phase = connected ? .connected : .searching
        scanner.devices = [
            Device(id: UUID(), name: "Beispiel-Laufband", services: ["1826"], signal: 3, order: 0),
            Device(id: UUID(), name: "Kopfhörer", services: [], signal: 2, order: 1),
            Device(id: UUID(), name: nil, services: [], signal: 1, order: 2),
        ]
        guard connected else { return scanner }
        var report = BeltReport(name: "Beispiel-Laufband", start: .now, advertisedServices: ["1826"])
        report.services = [.init(id: "1826", characteristics: [
            .init(id: "2ACD", properties: ["melden"]), .init(id: "2AD4", properties: ["lesen"], value: Data([0x64, 0x00, 0x58, 0x02, 0x0A, 0x00])),
            .init(id: "2AD9", properties: ["schreiben", "melden mit Antwort"]),
        ])]
        report.receive(Data([0x04, 0x04, 0x2C, 0x01, 0x7D, 0x00, 0x00, 0x96, 0x00]), service: "1826", characteristic: "2ACD")
        scanner.report = report
        scanner.canControl = true
        _ = scanner.control.received(speed: 3)
        return scanner
    }
}
