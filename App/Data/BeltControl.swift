import Foundation

/// Which command goes to the treadmill next, over the FTMS control point (2AD9). Knows nothing about CoreBluetooth:
/// every call returns the command to write now, if there is one. Stop always goes first and drops everything else.
struct BeltControl: Equatable {
    enum Command: Equatable {
        case request, start, stop
        case speed(Double)

        var data: Data {
            switch self {
            case .request: return Data([0x00])
            case .start: return Data([0x07])
            case .stop: return Data([0x08, 0x01])
            case .speed(let speed):
                let value = UInt16((speed * 100).rounded())
                return Data([0x02, UInt8(value & 0xFF), UInt8(value >> 8)])
            }
        }

        var text: String {
            switch self {
            case .request: "Steuerung anfragen"
            case .start: "Start"
            case .stop: "Stopp"
            case .speed(let speed): "Tempo \(Format.speed(speed)) km/h"
            }
        }
    }

    private(set) var inFlight: Command?
    private(set) var speed = 0.0
    private(set) var message: String?
    /// The belt got a start and neither stopped nor refused it.
    private(set) var isStarted = false
    private var queue: [Command] = []
    private var lowestSpeed: Double?
    private var sawMovement = false
    private var askedAgain = false
    private var stopAttempts = 0

    var isMoving: Bool { speed > 0 || isStarted }

    /// If the belt remembers an old speed, it is set back to `lowest` as soon as it runs faster.
    mutating func start(lowest: Double) -> Command? {
        guard !isMoving, inFlight == nil else { return nil }
        message = nil
        askedAgain = true
        lowestSpeed = lowest
        queue = [.start]
        return send(.request)
    }

    mutating func setSpeed(_ speed: Double) -> Command? {
        guard self.speed > 0, inFlight != .stop, !queue.contains(.stop) else { return nil }
        message = nil
        askedAgain = false
        lowestSpeed = nil
        queue = [.speed(speed)]
        return inFlight == nil ? next() : nil
    }

    mutating func stop() -> Command? {
        message = nil
        askedAgain = false
        lowestSpeed = nil
        queue = []
        stopAttempts = 1
        return send(.stop)
    }

    /// The belt answers with 80, the command and the result.
    mutating func answer(_ data: Data) -> Command? {
        let bytes = [UInt8](data)
        guard bytes.count >= 3, bytes[0] == 0x80, let command = inFlight, bytes[1] == command.data.first else { return nil }
        if bytes[2] == 1 {
            if command == .stop { isStarted = false }
            return next()
        }
        // 5: control not permitted. Ask for it once, then try again.
        if bytes[2] == 5, !askedAgain, command != .request {
            askedAgain = true
            queue = [command]
            return send(.request)
        }
        if command == .start { isStarted = false }
        return fail(command, "Das Band hat „\(command.text)“ abgelehnt.")
    }

    /// No answer in time, or the command could not be written.
    mutating func timeout() -> Command? {
        guard let command = inFlight else { return nil }
        if command == .stop, stopAttempts < 3 {
            stopAttempts += 1
            return send(.stop)
        }
        return fail(command, "Das Band hat auf „\(command.text)“ nicht geantwortet.")
    }

    mutating func received(speed: Double) -> Command? {
        self.speed = speed
        if speed > 0 {
            sawMovement = true
        } else if sawMovement {
            // Someone stopped it, maybe with the remote.
            isStarted = false
        }
        guard let lowest = lowestSpeed, speed > lowest + 0.05 else { return nil }
        lowestSpeed = nil
        queue.append(.speed(lowest))
        return inFlight == nil ? next() : nil
    }

    /// No values for a while. A running belt sends them every second, so after a stop it stands,
    /// even if the last value said something else.
    mutating func fellSilent() {
        if !isStarted { speed = 0 }
    }

    /// Machine status (2ADA): 2 is stopped or paused, 3 is stopped by the safety key.
    mutating func received(status: Data) {
        if let code = status.first, code == 2 || code == 3 { isStarted = false }
    }

    private mutating func fail(_ command: Command, _ text: String) -> Command? {
        // Even without control the stop is worth a try.
        if queue.contains(.stop) { return next() }
        queue = []
        inFlight = nil
        message = command == .stop ? "\(text) Stopp es mit der Fernbedienung oder am Netzschalter." : text
        return nil
    }

    private mutating func next() -> Command? {
        guard !queue.isEmpty else {
            inFlight = nil
            return nil
        }
        return send(queue.removeFirst())
    }

    private mutating func send(_ command: Command) -> Command {
        inFlight = command
        if command == .start {
            isStarted = true
            sawMovement = false
        }
        return command
    }
}
