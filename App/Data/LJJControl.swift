import Foundation

/// Commands for LIJIUJIA treadmills ("LJJ-…") that announce FTMS but refuse every command there.
/// They listen on the maker's own service FFB0: FFB2 takes commands, FFB1 reports.
/// Protocol: https://github.com/JordanNewell/hnk-treadmill-remote (LJJ P6), checked against the maker's app FITIME.
/// Like FITIME, it does not insist on an answer to the greeting: some belts might stay silent and still obey.
///
/// Knows nothing about CoreBluetooth: every call returns the command to write now, if there is one, and `timeout`
/// has to be called after its `wait`. Commands are not acknowledged, only the reported speed tells what the belt does.
/// Only `start` can start the belt. `stop` works at any time, also before the greeting.
struct LJJControl: Equatable {
    enum Command: Equatable {
        case hello, ready, start, stop
        case speed(Double)

        var data: Data {
            switch self {
            case .hello: return Data([0x88])
            case .ready: return Data([0x07, 0x00, 0x00, 0x00, 0x00, 0x2C, 0x09])
            case .start: return Self.frame(incline: 0, speed: 0, action: 0xF3)
            case .stop: return Self.frame(incline: 0, speed: 0, action: 0xF4)
            case .speed(let speed): return Self.frame(incline: 0, speed: UInt8((speed * 10).rounded()), action: 0x11)
            }
        }

        /// The last byte is the sum of everything behind FA EF.
        private static func frame(incline: UInt8, speed: UInt8, action: UInt8) -> Data {
            let body: [UInt8] = [0x11, 0x00, incline, 0x00, speed, action]
            return Data([0xFA, 0xEF] + body + [body.reduce(0, &+)])
        }

        var text: String {
            switch self {
            case .hello: "Anmelden 1"
            case .ready: "Anmelden 2"
            case .start: "Start"
            case .stop: "Stopp"
            case .speed(let speed): "Tempo \(Format.speed(speed)) km/h"
            }
        }

        /// Seconds until `timeout`.
        var wait: Double? {
            switch self {
            case .hello: 0.5
            case .ready: 3
            case .start: 10
            case .stop: 2
            case .speed: nil
            }
        }
    }

    enum Phase: Equatable { case locked, unlocking, ready }

    private(set) var phase = Phase.locked
    private(set) var speed = 0.0
    private(set) var message: String?
    /// The belt got a start and no stop since.
    private(set) var isStarted = false
    /// The belt has said something in this protocol.
    private(set) var hasAnswered = false
    /// Slowest and fastest speed, if the belt told it.
    private(set) var speedRange: ClosedRange<Double>?
    private var pending: Command?
    private var lowestSpeed: Double?
    private var sawMovement = false
    private var stopAttempts = 0
    /// The speed when the last stop was sent or checked.
    private var stopSpeed = 0.0
    /// Stopped before it moved: a stop during the countdown might get lost, so it is sent again in any case.
    private var stopsCountdown = false

    var isMoving: Bool { speed > 0 || isStarted }
    var isWaiting: Bool { pending != nil }
    /// Seconds until `timeout` has to be called, also if it returned no command.
    var wait: Double? { pending?.wait }

    mutating func unlock() -> Command? {
        guard phase != .unlocking, !isMoving, pending == nil else { return nil }
        phase = .unlocking
        hasAnswered = false
        message = nil
        return send(.hello)
    }

    /// If the belt remembers an old speed, it is set back to `lowest` as soon as it runs faster.
    mutating func start(lowest: Double) -> Command? {
        guard phase == .ready, !isMoving, pending == nil else { return nil }
        message = nil
        lowestSpeed = lowest
        isStarted = true
        sawMovement = false
        return send(.start)
    }

    mutating func setSpeed(_ speed: Double) -> Command? {
        guard phase == .ready, self.speed > 0, pending != .stop else { return nil }
        message = nil
        lowestSpeed = nil
        return send(.speed(speed))
    }

    mutating func stop() -> Command? {
        // A stop also ends the greeting, its next part must not follow.
        phase = .ready
        message = nil
        lowestSpeed = nil
        stopsCountdown = isStarted && !sawMovement
        isStarted = false
        stopAttempts = 1
        stopSpeed = speed
        return send(.stop)
    }

    /// The speed in a report from FFB1. "91" with F3 only says that the belt runs.
    static func speed(in data: Data) -> Double? {
        guard let bytes = checked(data), bytes[2] == 0x92 || (bytes[2] == 0x91 && bytes[7] != 0xF3) else { return nil }
        return Double(bytes[6]) / 10
    }

    private static func checked(_ data: Data) -> [UInt8]? {
        let bytes = [UInt8](data)
        guard bytes.count >= 9, bytes[0] == 0xFA, bytes[1] == 0xEF,
              bytes.dropFirst(2).dropLast().reduce(0, &+) == bytes.last else { return nil }
        return bytes
    }

    /// Something arrived on FFB1.
    mutating func received(_ data: Data) {
        let bytes = [UInt8](data.prefix(3))
        guard bytes.count == 3, bytes[0] == 0xFA, bytes[1] == 0xEF, (0x90...0x9F).contains(bytes[2]) else { return }
        hasAnswered = true
        if let report = Self.checked(data), report[2] == 0x90, report[5] > 0, report[5] <= report[6] {
            speedRange = Double(report[5]) / 10...Double(report[6]) / 10
        }
        if pending == .ready {
            pending = nil
            phase = .ready
        }
    }

    mutating func received(speed: Double) -> Command? {
        self.speed = speed
        if speed > 0 {
            sawMovement = true
            if pending == .start { pending = nil }
        } else if sawMovement {
            isStarted = false
            if pending == .stop {
                pending = nil
                message = nil
            }
        }
        guard let lowest = lowestSpeed, speed > lowest + 0.05 else { return nil }
        lowestSpeed = nil
        return send(.speed(lowest))
    }

    /// No values for a while. A running belt sends them every second, so after a stop it stands.
    mutating func fellSilent() {
        if !isStarted { speed = 0 }
    }

    mutating func timeout() -> Command? {
        guard let command = pending else { return nil }
        pending = nil
        switch command {
        case .hello:
            let command = send(.ready)
            if hasAnswered {
                pending = nil
                phase = .ready
            }
            return command
        case .ready:
            phase = .ready
            message = "Das Band hat auf die Anmeldung nicht geantwortet. Start und Stopp kannst Du trotzdem ausprobieren."
            return nil
        case .start:
            // Stop, so that it does not start late, when nobody expects it anymore.
            let command = stop()
            message = "Das Band hat keine Bewegung gemeldet. PadBuddy hat zur Sicherheit Stopp gesendet."
            return command
        case .stop:
            // It slows down over several seconds, another stop would change nothing.
            if speed > 0, speed < stopSpeed {
                stopSpeed = speed
                pending = .stop
                return nil
            }
            if stopAttempts < 3, speed > 0 || stopsCountdown {
                stopAttempts += 1
                return send(.stop)
            }
            if speed > 0 { message = "Das Band läuft noch. Stopp es mit der Fernbedienung oder am Netzschalter." }
            return nil
        case .speed:
            return nil
        }
    }

    private mutating func send(_ command: Command) -> Command {
        pending = command.wait == nil ? nil : command
        return command
    }
}
