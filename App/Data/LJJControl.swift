import Foundation

/// Commands for LIJIUJIA treadmills ("LJJ-…") that announce FTMS but refuse every command there.
/// They listen on the maker's own service FFB0: FFB2 takes commands, FFB1 reports.
/// Protocol: https://github.com/JordanNewell/hnk-treadmill-remote (LJJ P6, taken from the maker's app FITIME).
///
/// Knows nothing about CoreBluetooth: every call returns the command to write now, if there is one, and `timeout`
/// has to be called after its `wait`. Commands are not acknowledged, only the reported speed tells what the belt does.
/// Nothing can start the belt before it has answered in this protocol.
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
            case .hello: "Freischalten 1"
            case .ready: "Freischalten 2"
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
    private var pending: Command?
    private var hasAnswered = false
    private var lowestSpeed: Double?
    private var sawMovement = false
    private var stopAttempts = 0
    /// Stopped before it moved: a stop during the countdown might get lost, so it is sent again in any case.
    private var stopsCountdown = false

    var isMoving: Bool { speed > 0 || isStarted }
    var isWaiting: Bool { pending != nil }

    mutating func unlock() -> Command? {
        guard phase == .locked else { return nil }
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
        guard phase == .ready else { return nil }
        message = nil
        lowestSpeed = nil
        stopsCountdown = isStarted && !sawMovement
        isStarted = false
        stopAttempts = 1
        return send(.stop)
    }

    /// Something arrived on FFB1. The belt stays silent there until it accepts the greeting.
    mutating func received(_ data: Data) {
        let bytes = [UInt8](data.prefix(3))
        guard bytes.count == 3, bytes[0] == 0xFA, bytes[1] == 0xEF, (0x90...0x9F).contains(bytes[2]) else { return }
        hasAnswered = true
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
            phase = .locked
            message = "Das Band hat auf das Freischalten nicht geantwortet. Bitte schick den Bericht. Gibt es in der Suche auch ein Gerät „LJJ-sports“, versuch es damit."
            return nil
        case .start:
            // Stop, so that it does not start late, when nobody expects it anymore.
            let command = stop()
            message = "Das Band ist nicht angelaufen. PadBuddy hat zur Sicherheit Stopp gesendet."
            return command
        case .stop:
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
