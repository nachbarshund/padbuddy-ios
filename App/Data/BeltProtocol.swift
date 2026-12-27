import Foundation

/// What a treadmill offers over Bluetooth, judged by its services. Knows nothing about CoreBluetooth.
enum BeltProtocol: Equatable {
    /// The Bluetooth standard for fitness machines.
    case ftms(hasSpeed: Bool, hasControl: Bool)
    case kingSmith
    case fitShow
    case unknown

    /// Services by their short IDs, each with its characteristics.
    init(services: [String: [String]]) {
        if let found = services["1826"] {
            self = .ftms(hasSpeed: found.contains("2ACD"), hasControl: found.contains("2AD9"))
        } else if let found = services["FE00"], found.contains("FE01"), found.contains("FE02") {
            self = .kingSmith
        } else if let found = services["FFF0"], found.contains("FFF1"), found.contains("FFF2") {
            self = .fitShow
        } else {
            self = .unknown
        }
    }

    var title: String {
        switch self {
        case .ftms(true, _): "Standard-Laufband erkannt"
        case .ftms: "Standard erkannt, aber ohne Tempo"
        case .kingSmith: "Vermutlich WalkingPad-Protokoll"
        case .fitShow: "Vermutlich FitShow-Protokoll"
        case .unknown: "Unbekanntes Protokoll"
        }
    }

    var text: String {
        switch self {
        case .ftms(true, true): "Dein Laufband spricht FTMS, meldet sein Tempo und bietet eine Steuerung an. Ob die Steuerung funktioniert, ist noch nicht geprüft."
        case .ftms(true, false): "Dein Laufband spricht FTMS und meldet sein Tempo. Eine Steuerung bietet es nicht an."
        case .ftms: "Das Gerät spricht FTMS, bietet aber keine Laufband-Werte an. Vielleicht ist es ein anderes Sportgerät."
        case .kingSmith: "Die Dienste passen zu älteren WalkingPads von KingSmith. Werte schickt so ein Band erst auf Anfrage, deshalb kann es hier still bleiben."
        case .fitShow: "Die Dienste passen zu FitShow. Andere Geräte nutzen dieselben Nummern, sicher ist es also nicht. Der Bericht zeigt mehr."
        case .unknown: "Das Gerät nutzt weder FTMS noch ein Protokoll, das PadBuddy kennt. Mit dem Bericht lässt sich prüfen, ob es trotzdem geht."
        }
    }

    /// A guess from the advertisement, only used to sort the list.
    static func looksLikeBelt(name: String?, services: [String]) -> Bool {
        if services.contains("1826") || services.contains("FE00") { return true }
        guard let name = name?.lowercased() else { return false }
        return ["walkingpad", "kingsmith", "treadmill", "laufband", "sperax", "urevo", "superun", "deerrun", "pitpat", "treadly"].contains { name.contains($0) }
            || ["ks-", "fs-"].contains { name.hasPrefix($0) }
    }

    /// "0000FE00-0000-1000-8000-00805F9B34FB" and "FE00" are the same ID.
    static func shortID(_ id: String) -> String {
        let id = id.uppercased()
        guard id.count == 36, id.hasPrefix("0000"), id.hasSuffix("-0000-1000-8000-00805F9B34FB") else { return id }
        return String(id.dropFirst(4).prefix(4))
    }

    static func name(of id: String) -> String? {
        [
            "1800": "Gerät", "1801": "Attribute", "180A": "Geräteinfo", "180D": "Puls", "180F": "Batterie", "1814": "Laufsensor", "1826": "FTMS",
            "2A00": "Name", "2A19": "Batteriestand", "2A24": "Modell", "2A26": "Firmware", "2A27": "Hardware", "2A28": "Software", "2A29": "Hersteller",
            "2ACC": "Funktionen", "2ACD": "Laufband-Werte", "2AD3": "Trainingsstatus", "2AD4": "Tempobereich", "2AD5": "Steigungsbereich",
            "2AD9": "Steuerung", "2ADA": "Gerätestatus",
        ][id]
    }

    /// These hold readable text.
    static let textIDs: Set = ["2A00", "2A24", "2A26", "2A27", "2A28", "2A29"]
    /// Serial number and system ID identify the single device and don't help here.
    static let privateIDs: Set = ["2A25", "2A23"]
}

/// The values of characteristic 2ACD (Treadmill Data) that PadBuddy needs.
struct TreadmillData: Equatable {
    var speed: Double?
    var meters: Int?
    var seconds: Int?

    init(speed: Double?, meters: Int? = nil, seconds: Int?) {
        self.speed = speed
        self.meters = meters
        self.seconds = seconds
    }

    init?(_ data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count >= 2 else { return nil }
        let flags = Int(bytes[0]) | Int(bytes[1]) << 8
        func has(_ bit: Int) -> Bool { flags & (1 << bit) != 0 }
        var position = 2
        func number(_ size: Int) -> Int? {
            guard position + size <= bytes.count else { return nil }
            defer { position += size }
            return (0..<size).reduce(0) { $0 | Int(bytes[position + $1]) << (8 * $1) }
        }
        // Bit 0 set means that the speed is missing, the other bits say that a field is there.
        if !has(0) {
            guard let value = number(2) else { return nil }
            speed = Double(value) / 100
        }
        if has(1) { position += 2 }
        if has(2) {
            guard let value = number(3) else { return nil }
            meters = value
        }
        if has(3) { position += 4 }
        if has(4) { position += 4 }
        // Devices disagree on the size of the pace fields, so nothing behind them is certain.
        if has(5) || has(6) { return }
        if has(7) { position += 5 }
        if has(8) { position += 1 }
        if has(9) { position += 1 }
        if has(10) { seconds = number(2) }
    }
}
