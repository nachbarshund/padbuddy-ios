import CoreBluetooth
import Observation

/// Searches for the treadmill, connects, listens and passes on commands. Nothing here starts the belt by itself:
/// `startBelt` is only called after a tap and a confirmation. Bluetooth calls back on the main queue.
@Observable
final class BeltScanner: NSObject {
    enum Phase: Equatable {
        /// `waiting`: looks for the treadmill it knows and connects on its own.
        case idle, waiting, searching, connecting, reading, connected
        case ended(String)
    }

    struct Device: Identifiable, Equatable {
        var peripheral: UUID
        var name: String?
        var services: [String]
        var companyID: String?
        /// Only for treadmills that take turns with several names.
        var companyData: String?
        /// The strongest signal so far, 0 to 3, so the list settles instead of jumping.
        var signal: Int
        var order: Int
        /// LIJIUJIA treadmills switch between "LJJ-…" and "LJJ-sports" all the time. Each name is a device of its own here.
        var id: String { hasOwnEntry ? "\(peripheral) \(name ?? "")" : "\(peripheral)" }
        var hasOwnEntry: Bool { name?.hasPrefix("LJJ") == true }
        /// The name the maker's app connects to.
        var isLJJSports: Bool { name == "LJJ-sports" }
        var looksLikeBelt: Bool { BeltProtocol.looksLikeBelt(name: name, services: services) }
    }

    /// The treadmill that worked last.
    struct Saved: Codable, Equatable {
        var id: UUID
        var name: String?

        /// An LJJ belt only listens properly behind the name that worked. "LJJ-sports" is also known by its service.
        func matches(id: UUID, name: String?, services: [String]) -> Bool {
            guard id == self.id else { return false }
            guard let own = self.name, own.hasPrefix("LJJ") else { return true }
            return name == own || (own == "LJJ-sports" && services.contains("FFB0"))
        }
    }

    private(set) var saved: Saved?
    var savedName: String? { saved.map { $0.name ?? "Laufband" } }
    /// Every message with treadmill data, for the running walk.
    @ObservationIgnored var onData: ((TreadmillData) -> Void)?
    /// No more messages: the connection is gone or the belt fell silent.
    @ObservationIgnored var onSilence: (() -> Void)?
    /// Disconnected on purpose, so it does not come back on its own.
    @ObservationIgnored private var staysAway = false

    private(set) var phase = Phase.idle
    private(set) var bluetooth = CBManagerState.unknown
    private(set) var devices: [Device] = []
    private(set) var report: BeltReport?
    private(set) var isExample = false
    private var control = BeltControl()
    private var ljj = LJJControl()
    /// The answers of the FTMS control point arrive.
    private var hasControlPoint = false
    /// FFB2 is there for commands.
    private var hasLJJ = false

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var current: CBPeripheral?
    @ObservationIgnored private var openServices = 0
    @ObservationIgnored private var timeout: Timer?
    @ObservationIgnored private var controlPoint: CBCharacteristic?
    /// The name to wait for before connecting.
    @ObservationIgnored private var awaitedName: String?
    @ObservationIgnored private var ljjInput: CBCharacteristic?
    @ObservationIgnored private var ljjOutput: CBCharacteristic?
    @ObservationIgnored private var model: CBCharacteristic?
    /// Treadmill data of an LJJ belt, only wanted after the greeting.
    @ObservationIgnored private var lateNotifications: [CBCharacteristic] = []
    @ObservationIgnored private var ljjTimeout: Timer?
    @ObservationIgnored private var answerTimeout: Timer?
    @ObservationIgnored private var silence: Timer?

    /// Likely treadmills first, then the closest.
    var sortedDevices: [Device] {
        devices.sorted {
            if $0.looksLikeBelt != $1.looksLikeBelt { return $0.looksLikeBelt }
            if $0.isLJJSports != $1.isLJJSports { return $0.isLJJSports }
            if $0.signal != $1.signal { return $0.signal > $1.signal }
            return $0.order < $1.order
        }
    }

    override init() {
        saved = UserDefaults.standard.data(forKey: "belt").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        super.init()
    }

    var isEnded: Bool { if case .ended = phase { true } else { false } }

    /// Connected, and it takes commands.
    var isReady: Bool { phase == .connected && canControl && (!hasLJJ || ljj.phase == .ready) }

    /// Looks for the known treadmill until it is there. Never moves it. A tap also brings back one that was disconnected on purpose.
    func reconnect(byTap: Bool = false) {
        if byTap { staysAway = false }
        guard !isExample, saved != nil, !staysAway, current == nil, phase != .searching, phase != .waiting else { return }
        phase = .waiting
        startCentral()
    }

    /// The search does not work in the background. A connection stays.
    func pauseSearch() {
        guard phase == .waiting || phase == .searching else { return }
        central?.stopScan()
        phase = .idle
    }

    func forget() {
        disconnect()
        pauseSearch()
        saved = nil
        UserDefaults.standard.removeObject(forKey: "belt")
    }

    private func rememberIfReady() {
        guard !isExample, isReady, !hasLJJ || ljj.hasAnswered, let current, let report else { return }
        let belt = Saved(id: current.identifier, name: report.name == Self.unnamed ? nil : report.name)
        guard belt != saved else { return }
        saved = belt
        UserDefaults.standard.set(try? JSONEncoder().encode(belt), forKey: "belt")
    }

    private static let unnamed = "ohne Namen"

    private func startCentral() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        } else {
            scan()
        }
    }

    /// The first call makes iOS ask for permission.
    func search() {
        guard !isExample else { return }
        end("Verbindung getrennt.")
        staysAway = false
        report = nil
        devices = []
        peripherals = [:]
        phase = .searching
        startCentral()
    }

    func connect(_ device: Device) {
        guard let central, let peripheral = peripherals[device.peripheral], phase == .searching else { return }
        prepare(peripheral, name: device.name, services: device.services, companyID: device.companyID)
        let names = devices.filter { $0.peripheral == device.peripheral && $0.hasOwnEntry }
        report?.announcements = names.map {
            "\($0.name ?? "") · Dienste \($0.services.isEmpty ? "keine" : $0.services.joined(separator: ", ")) · Hersteller-Daten \($0.companyData ?? "keine")"
        }
        if names.count > 1, device.hasOwnEntry {
            // Keeps scanning until the belt shows this name again, in case the name decides what it listens to.
            awaitedName = device.name
        } else {
            central.stopScan()
            central.connect(peripheral)
        }
    }

    private func prepare(_ peripheral: CBPeripheral, name: String?, services: [String], companyID: String?) {
        current = peripheral
        peripheral.delegate = self
        report = BeltReport(name: name ?? Self.unnamed, start: .now, advertisedServices: services, companyID: companyID)
        phase = .connecting
        // iOS itself would try forever.
        limit(15, message: "Das Gerät hat nicht geantwortet. Schließ die App des Herstellers, geh näher heran und versuch es noch einmal.")
    }

    /// Ends the connection for good and keeps the report.
    func disconnect() {
        staysAway = true
        end("Verbindung getrennt.")
    }

    func note(_ text: String) {
        report?.note(text)
    }

    // MARK: Commands

    /// The treadmill takes commands.
    var canControl: Bool { (hasLJJ || hasControlPoint) && speedRange != nil }
    /// LJJ belts get a greeting first. Stopping is possible before that.
    var canStart: Bool { canControl && !isMoving && !isWaiting && (!hasLJJ || ljj.phase == .ready) }
    /// The belt did not react to the greeting.
    var canGreetAgain: Bool { hasLJJ && ljj.phase == .ready && !ljj.hasAnswered && !isMoving && !isWaiting }
    /// LJJ belts take 1 to 3 km/h for the test if they do not tell their range.
    var speedRange: ClosedRange<Double>? { report?.speedRange ?? (hasLJJ ? ljj.speedRange ?? 1...3 : nil) }
    var isMoving: Bool { hasLJJ ? ljj.isMoving : control.isMoving }
    var isWaiting: Bool { hasLJJ ? ljj.isWaiting : control.inFlight != nil }
    var speed: Double { hasLJJ ? ljj.speed : control.speed }
    var message: String? { hasLJJ ? ljj.message : control.message }

    /// The order of the maker's app: greeting, model, listen, second greeting. It does not move the belt.
    func greet() {
        guard hasLJJ, let current, let command = ljj.unlock() else { return }
        send(command)
        if let model { current.readValue(for: model) }
        if let ljjOutput { current.setNotifyValue(true, for: ljjOutput) }
    }

    private func listenToTheRest() {
        guard hasLJJ, ljj.phase == .ready, let current else { return }
        lateNotifications.forEach { current.setNotifyValue(true, for: $0) }
        lateNotifications = []
    }

    func startBelt() {
        guard canStart, let lowest = speedRange?.lowerBound else { return }
        if hasLJJ { send(ljj.start(lowest: lowest)) } else { send(control.start(lowest: lowest)) }
    }

    func stopBelt() {
        if hasLJJ { send(ljj.stop()) } else { send(control.stop()) }
    }

    func setSpeed(_ speed: Double) {
        guard speedRange?.contains(speed) == true else { return }
        if hasLJJ { send(ljj.setSpeed(speed)) } else { send(control.setSpeed(speed)) }
    }

    private func send(_ command: LJJControl.Command?) {
        guard let command, let current, let ljjInput else { return }
        report?.note("GESENDET \(command.text): \(BeltReport.describe(command.data, id: "FFB2"))")
        current.writeValue(command.data, for: ljjInput, type: ljjInput.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse)
        // A new speed must not cancel the waiting for something else.
        if let wait = command.wait { scheduleLJJTimeout(wait) }
    }

    private func scheduleLJJTimeout(_ wait: Double) {
        ljjTimeout?.invalidate()
        ljjTimeout = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self else { return }
            if let next = self.ljj.timeout() {
                self.send(next)
            } else if let wait = self.ljj.wait {
                self.scheduleLJJTimeout(wait)
            }
            self.listenToTheRest()
            self.rememberIfReady()
        }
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
        guard let central, central.state == .poweredOn, phase == .searching || phase == .waiting else { return }
        guard phase == .searching else {
            return central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        }
        // A device that another app is connected to no longer announces itself.
        for peripheral in central.retrieveConnectedPeripherals(withServices: ["1826", "FE00", "FFF0", "FFB0"].map { CBUUID(string: $0) }) {
            found(peripheral, name: peripheral.name, services: [], companyID: nil, signal: 3, companyData: nil)
        }
        // No filter: a belt with its own protocol would stay invisible.
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func found(_ peripheral: CBPeripheral, name: String?, services: [String], companyID: String?, signal: Int, companyData: String?) {
        peripherals[peripheral.identifier] = peripheral
        let new = Device(peripheral: peripheral.identifier, name: name, services: services, companyID: companyID, companyData: companyData, signal: signal, order: devices.count)
        guard let index = devices.firstIndex(where: { new.hasOwnEntry ? $0.id == new.id : $0.peripheral == new.peripheral }) else {
            devices.append(new)
            return
        }
        var device = devices[index]
        if !device.hasOwnEntry { device.name = name ?? device.name }
        device.services += services.filter { !device.services.contains($0) }
        device.companyID = companyID ?? device.companyID
        device.companyData = companyData ?? device.companyData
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
        let message = isMoving ? "\(message) Das Band läuft vielleicht noch. Stopp es mit der Fernbedienung." : message
        answerTimeout?.invalidate()
        silence?.invalidate()
        ljjTimeout?.invalidate()
        controlPoint = nil
        hasControlPoint = false
        control = BeltControl()
        awaitedName = nil
        ljjInput = nil
        ljjOutput = nil
        model = nil
        lateNotifications = []
        hasLJJ = false
        ljj = LJJControl()
        current = nil
        report?.note(message)
        central?.stopScan()
        central?.cancelPeripheralConnection(peripheral)
        phase = .ended(message)
        onSilence?()
    }

    private func finishReading() {
        guard phase == .reading, openServices == 0 else { return }
        timeout?.invalidate()
        timeout = nil
        phase = .connected
        rememberIfReady()
        guard hasLJJ else {
            lateNotifications.forEach { current?.setNotifyValue(true, for: $0) }
            return
        }
        // The belt needs a moment after connecting.
        ljjTimeout = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in self?.greet() }
    }
}

extension BeltScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetooth = central.state
        if central.state == .poweredOn { scan() } else { end("Bluetooth ist nicht mehr verfügbar.") }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        if let awaitedName, peripheral === current, name == awaitedName {
            self.awaitedName = nil
            central.stopScan()
            central.connect(peripheral)
            return
        }
        guard phase == .searching || phase == .waiting else { return }
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map(\.shortID)
        let companyData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let company = companyData.flatMap { data -> String? in
            let bytes = [UInt8](data.prefix(2))
            return bytes.count == 2 ? String(format: "%02X%02X", bytes[1], bytes[0]) : nil
        }
        if phase == .waiting {
            guard let saved, saved.matches(id: peripheral.identifier, name: advertisementData[CBAdvertisementDataLocalNameKey] as? String, services: services) else { return }
            central.stopScan()
            prepare(peripheral, name: saved.name, services: services, companyID: company)
            report?.note("Bekanntes Laufband gefunden")
            central.connect(peripheral)
            return
        }
        // 127 means that the signal is not known.
        let strength = rssi.intValue == 127 ? -100 : rssi.intValue
        let signal = strength > -60 ? 3 : strength > -75 ? 2 : strength > -90 ? 1 : 0
        found(peripheral, name: name, services: services, companyID: company, signal: signal,
              companyData: name?.hasPrefix("LJJ") == true ? companyData.map { BeltReport.describe($0, id: "") } : nil)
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
        let isLJJ = report?.name.hasPrefix("LJJ") == true
        for characteristic in characteristics {
            let id = characteristic.uuid.shortID
            if characteristic.properties.contains(.read), !BeltProtocol.privateIDs.contains(id) { peripheral.readValue(for: characteristic) }
            if id == "2AD9" { controlPoint = characteristic }
            if id == "2A24" { model = characteristic }
            if isLJJ, id == "FFB2" {
                ljjInput = characteristic
                hasLJJ = true
            }
            if isLJJ, id == "FFB1" { ljjOutput = characteristic }
            // Like the maker's app: an LJJ belt is not asked to report anything before the greeting, and the refusing 2AD9 never.
            if isLJJ, !["2A05", "2A19"].contains(id) {
                if ["2ACD", "2ADA"].contains(id) { lateNotifications.append(characteristic) }
                continue
            }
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
                silence = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
                    self?.control.fellSilent()
                    self?.ljj.fellSilent()
                    self?.onSilence?()
                }
                if let data = TreadmillData(value) {
                    if let speed = data.speed {
                        if hasLJJ { send(ljj.received(speed: speed)) } else { send(control.received(speed: speed)) }
                    }
                    onData?(data)
                }
            case "FFB1":
                ljj.received(value)
                // The standard values are more precise, if they arrive.
                if silence?.isValid != true, let speed = LJJControl.speed(in: value) { send(ljj.received(speed: speed)) }
                listenToTheRest()
                rememberIfReady()
            case "2AD9": send(control.answer(value))
            case "2ADA": control.received(status: value)
            default: break
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === current, let error else { return }
        report?.note("Senden fehlgeschlagen: \(error.localizedDescription)")
        if characteristic === controlPoint { send(control.timeout()) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === current, let service = characteristic.service?.uuid.shortID else { return }
        if characteristic === controlPoint {
            hasControlPoint = characteristic.isNotifying
            rememberIfReady()
        }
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

extension BeltScanner: WalkBelt {
    var isDemo: Bool { isExample }
    var clock: Date { .now }
}

extension BeltScanner {
    /// Made-up devices for pictures, because the simulator has no Bluetooth.
    static func example(connected: Bool) -> BeltScanner {
        let scanner = BeltScanner()
        scanner.isExample = true
        scanner.saved = nil
        scanner.bluetooth = .poweredOn
        scanner.phase = connected ? .connected : .searching
        scanner.devices = [
            Device(peripheral: UUID(), name: "Beispiel-Laufband", services: ["1826"], signal: 3, order: 0),
            Device(peripheral: UUID(), name: "Kopfhörer", services: [], signal: 2, order: 1),
            Device(peripheral: UUID(), name: nil, services: [], signal: 1, order: 2),
        ]
        guard connected else { return scanner }
        var report = BeltReport(name: "Beispiel-Laufband", start: .now, advertisedServices: ["1826"])
        report.services = [.init(id: "1826", characteristics: [
            .init(id: "2ACD", properties: ["melden"]), .init(id: "2AD4", properties: ["lesen"], value: Data([0x64, 0x00, 0x58, 0x02, 0x0A, 0x00])),
            .init(id: "2AD9", properties: ["schreiben", "melden mit Antwort"]),
        ])]
        report.receive(Data([0x04, 0x04, 0x2C, 0x01, 0x7D, 0x00, 0x00, 0x96, 0x00]), service: "1826", characteristic: "2ACD")
        scanner.report = report
        scanner.hasControlPoint = true
        _ = scanner.control.received(speed: 3)
        return scanner
    }
}
