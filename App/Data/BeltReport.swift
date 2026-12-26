import Foundation

/// Everything one Bluetooth device showed about itself, as text to pass on.
struct BeltReport: Equatable {
    struct Characteristic: Equatable, Identifiable {
        var id: String
        var properties: [String]
        var value: Data?
        var error: String?
    }

    struct Service: Equatable, Identifiable {
        var id: String
        var characteristics: [Characteristic] = []
    }

    struct Entry: Equatable {
        var seconds: Double
        var text: String
    }

    static let logLimit = 1500

    var name: String
    var start: Date
    var advertisedServices: [String] = []
    var companyID: String?
    var services: [Service] = []
    private(set) var log: [Entry] = []
    private(set) var droppedEntries = 0

    var beltProtocol: BeltProtocol {
        BeltProtocol(services: Dictionary(services.map { ($0.id, $0.characteristics.map(\.id)) }, uniquingKeysWith: +))
    }

    /// The last values, if the device reports them in the standard way.
    var treadmillData: TreadmillData? {
        services.first { $0.id == "1826" }?.characteristics.first { $0.id == "2ACD" }?.value.flatMap(TreadmillData.init)
    }

    mutating func note(_ text: String, now: Date = .now) {
        guard log.count < Self.logLimit else { droppedEntries += 1; return }
        log.append(Entry(seconds: now.timeIntervalSince(start), text: text))
    }

    /// Keeps the value and logs it if it changed.
    mutating func receive(_ value: Data, service: String, characteristic: String, now: Date = .now) {
        guard let (s, c) = position(service, characteristic), services[s].characteristics[c].value != value else { return }
        services[s].characteristics[c].value = value
        services[s].characteristics[c].error = nil
        note("\(characteristic): \(Self.describe(value, id: characteristic))", now: now)
    }

    mutating func fail(_ message: String, service: String, characteristic: String) {
        guard let (s, c) = position(service, characteristic) else { return }
        services[s].characteristics[c].error = message
    }

    private func position(_ service: String, _ characteristic: String) -> (Int, Int)? {
        guard let s = services.firstIndex(where: { $0.id == service }),
              let c = services[s].characteristics.firstIndex(where: { $0.id == characteristic }) else { return nil }
        return (s, c)
    }

    static func describe(_ value: Data, id: String) -> String {
        if BeltProtocol.textIDs.contains(id), let text = String(data: value, encoding: .utf8) {
            return "„\(text.trimmingCharacters(in: .controlCharacters))“"
        }
        return value.isEmpty ? "leer" : value.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    static func title(_ id: String) -> String {
        BeltProtocol.name(of: id).map { "\(id) \($0)" } ?? id
    }

    var text: String {
        var lines = [
            "PadBuddy Laufband-Bericht",
            "App: \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")",
            "Gerät: \(name)",
            "Zeit: \(Format.day(start)), \(Format.time(start))",
            "Ergebnis: \(beltProtocol.title)",
            "Angekündigte Dienste: \(advertisedServices.isEmpty ? "keine" : advertisedServices.joined(separator: ", "))",
        ]
        if let companyID { lines.append("Hersteller-Nummer: \(companyID)") }
        lines += ["", "DIENSTE"]
        for service in services {
            lines.append(Self.title(service.id))
            for item in service.characteristics {
                var line = "  \(Self.title(item.id)) [\(item.properties.joined(separator: ", "))]"
                if let value = item.value { line += " = \(Self.describe(value, id: item.id))" }
                if let error = item.error { line += " Fehler: \(error)" }
                lines.append(line)
            }
        }
        lines += ["", "VERLAUF (Sekunden seit dem Verbinden)"]
        lines += log.map { String(format: "%.1f", $0.seconds) + "  " + $0.text }
        if droppedEntries > 0 { lines.append("Danach \(droppedEntries) weitere Einträge nicht aufgezeichnet.") }
        return lines.joined(separator: "\n")
    }
}
