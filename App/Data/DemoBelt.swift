import Foundation
import Observation

/// Behaves like a treadmill: counts down before it moves, changes its speed slowly and reports speed and time.
struct BeltSimulator: Equatable {
    /// Measured on a real LJJ belt: about 3 seconds until it moves, about 6 seconds from 3 km/h to a stop.
    static let countdown = 3.0
    static let speedChange = 0.5
    static let slowest = 1.0
    /// What an LJJ belt answers to the greeting: it takes 1.0 to 6.0 km/h.
    static let greeting = Data([0xFA, 0xEF, 0x90, 0x00, 0x00, 0x0A, 0x3C, 0x00, 0xD6])

    private var speed = 0.0
    private var target = 0.0
    private var countdown: Double?
    private var seconds = 0.0

    mutating func obey(_ command: LJJControl.Command) {
        switch command {
        case .hello, .ready: break
        case .start:
            guard speed == 0, countdown == nil else { return }
            countdown = Self.countdown
        case .stop:
            countdown = nil
            target = 0
        case .speed(let speed):
            if target > 0 { target = speed }
        }
    }

    /// Returns the next message. With a higher pace only the time on the belt's clock passes faster, start and stop do not.
    mutating func advance(by passed: Double, pace: Double) -> TreadmillData {
        if let left = countdown {
            countdown = left > passed ? left - passed : nil
            if countdown == nil {
                target = Self.slowest
                speed = Self.slowest
            }
        } else {
            let change = Self.speedChange * passed
            speed = min(speed + change, max(speed - change, target))
        }
        // Like the real one it starts at zero again after every stop.
        seconds = speed > 0 ? seconds + passed * pace : 0
        return TreadmillData(speed: (speed * 10).rounded() / 10, seconds: Int(seconds))
    }
}

/// A treadmill that only exists in the app, to use and develop PadBuddy without a real one. It has no Bluetooth
/// and can never move anything. The commands go through the same `LJJControl` as those for a real LJJ belt.
@Observable
final class DemoBelt: WalkBelt {
    /// 45 minutes pass in 45 seconds.
    static let timeLapse = 60.0

    let isDemo = true
    let savedName: String? = "Demo-Laufband"
    private var control = LJJControl()
    @ObservationIgnored private var simulator = BeltSimulator()
    @ObservationIgnored var onData: ((TreadmillData) -> Void)?
    @ObservationIgnored var onSilence: (() -> Void)?
    @ObservationIgnored private(set) var clock: Date
    @ObservationIgnored private let pace: Double
    @ObservationIgnored private var lastTick: Date
    @ObservationIgnored private var timer: Timer?
    /// Seconds until the control wants to know that nothing happened.
    @ObservationIgnored private var wait: Double?

    init(pace: Double = 1, now: Date = .now) {
        self.pace = pace
        clock = now
        lastTick = now
        _ = control.unlock()
        control.received(BeltSimulator.greeting)
        _ = control.timeout()
    }

    deinit { timer?.invalidate() }

    var isReady: Bool { control.phase == .ready }
    var isMoving: Bool { control.isMoving }
    var canStart: Bool { isReady && !isMoving && !control.isWaiting }
    var speed: Double { control.speed }
    var speedRange: ClosedRange<Double>? { control.speedRange }
    var message: String? { control.message }

    func startBelt() {
        guard canStart, let lowest = speedRange?.lowerBound else { return }
        send(control.start(lowest: lowest))
    }

    func stopBelt() { send(control.stop()) }

    func setSpeed(_ speed: Double) {
        guard speedRange?.contains(speed) == true else { return }
        send(control.setSpeed(speed))
    }

    /// Begins to report, once a second like a real belt, or more often if the time passes faster.
    func connect() {
        guard timer == nil else { return }
        lastTick = .now
        let timer = Timer(timeInterval: pace > 1 ? 0.25 : 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// While iOS holds the app in the background the demo stands still, it does not catch up.
    func tick(now: Date = .now) {
        let passed = min(2, max(0, now.timeIntervalSince(lastTick)))
        lastTick = now
        advance(by: passed)
    }

    /// Walks some seconds at once, for pictures and tests.
    func skip(_ seconds: Int) {
        for _ in 0..<seconds { advance(by: 1) }
    }

    private func advance(by passed: Double) {
        clock += passed * pace
        let data = simulator.advance(by: passed, pace: pace)
        if let speed = data.speed { send(control.received(speed: speed)) }
        if let left = wait {
            wait = left > passed ? left - passed : nil
            if wait == nil {
                if let next = control.timeout() { send(next) } else { wait = control.wait }
            }
        }
        onData?(data)
    }

    private func send(_ command: LJJControl.Command?) {
        guard let command else { return }
        simulator.obey(command)
        // A new speed must not cancel the waiting for something else.
        if let wait = command.wait { self.wait = wait }
    }
}
