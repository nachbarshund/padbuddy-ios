import Foundation
import Observation

/// Stands for a treadmill PadBuddy is not connected to. The user operates it and tells the app how fast it runs. It never moves anything.
/// The clock of the iPhone decides how long the walk is: iOS stops the app in the background, afterwards it catches up.
@Observable
final class ManualBelt: WalkBelt {
    /// Enough to go on after iOS has closed the app.
    struct State: Codable, Equatable {
        var speed: Double
        /// When the belt started to run, nil while it stands.
        var begin: Date?
        /// Everything until here has been counted.
        var clock: Date
    }

    /// Time that passed unseen, and nobody knows whether it was spent walking.
    struct Gap: Equatable {
        var start: Date
        var end: Date
        /// Nobody has paused the walk since.
        var goesOn: Bool
    }

    /// Without any sign of life for longer than this the walk was probably forgotten, so the app asks.
    static let longestAbsence = 7200.0
    static let range = 1.0...12.0
    /// Shorter than the gap that `BeltWalk` leaves out.
    private static let part = 30.0

    let isDemo = false
    let isManual = true
    let isReady = true
    let savedName: String? = nil
    let message: String? = nil
    let speedRange: ClosedRange<Double>? = ManualBelt.range
    private(set) var speed: Double
    private(set) var gap: Gap?
    private var begin: Date?
    @ObservationIgnored private(set) var clock: Date
    @ObservationIgnored var onData: ((TreadmillData) -> Void)?
    @ObservationIgnored var onSilence: (() -> Void)?
    @ObservationIgnored private var timer: Timer?

    init(speed: Double, now: Date = .now) {
        self.speed = min(Self.range.upperBound, max(Self.range.lowerBound, speed))
        clock = now
    }

    init(_ state: State) {
        speed = state.speed
        begin = state.begin
        clock = state.clock
    }

    deinit { timer?.invalidate() }

    var state: State { State(speed: speed, begin: begin, clock: clock) }
    var isMoving: Bool { begin != nil && gap == nil }
    var canStart: Bool { !isMoving }

    func startBelt() { start(now: .now) }
    func stopBelt() { stop(now: .now) }
    func setSpeed(_ speed: Double) { setSpeed(speed, now: .now) }

    func start(now: Date) {
        guard !isMoving else { return }
        // Going on without an answer leaves the gap out.
        gap = nil
        clock = now
        begin = now
        report(speed)
    }

    func stop(now: Date) {
        tick(now: now)
        if gap != nil {
            gap?.goesOn = false
        } else if begin != nil {
            begin = nil
            report(0)
        }
    }

    /// Until now the old speed counts.
    func setSpeed(_ speed: Double, now: Date) {
        guard Self.range.contains(speed) else { return }
        tick(now: now)
        self.speed = speed
    }

    /// Counts once a second as long as the app runs.
    func connect() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func tick(now: Date = .now) {
        guard isMoving else { return }
        if now.timeIntervalSince(clock) > Self.longestAbsence {
            gap = Gap(start: clock, end: now, goesOn: true)
            report(0)
        } else {
            count(until: now)
        }
    }

    /// Was the user on the belt during the gap?
    func answer(wasWalking: Bool, now: Date = .now) {
        guard let gap else { return }
        self.gap = nil
        if wasWalking { count(until: gap.end) }
        if wasWalking, gap.goesOn {
            tick(now: now)
        } else {
            begin = nil
            report(0)
        }
    }

    private func count(until end: Date) {
        while clock < end {
            clock = min(end, clock.addingTimeInterval(Self.part))
            report(speed)
        }
    }

    private func report(_ speed: Double) {
        onData?(TreadmillData(speed: speed, seconds: begin.map { Int(clock.timeIntervalSince($0)) } ?? 0))
    }
}

/// An open walk without a connection, as it is kept on the iPhone.
struct ManualWalk: Codable, Equatable {
    var belt: ManualBelt.State
    var walk: BeltWalk
}
