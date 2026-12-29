import Foundation
import Observation

/// The walk on the connected treadmill, or on the simulated one: passes taps on to the belt and collects what it reports.
@MainActor
@Observable
final class BeltSession {
    let belt: any WalkBelt
    private(set) var walk: BeltWalk
    /// The belt slows down and the walk is over as soon as it stands.
    private(set) var isEnding = false
    /// The belt got the last stop and really becomes slower, so there is nothing left to tap.
    private(set) var isSlowingDown = false
    /// Shown until the belt reports its new speed.
    private var wantedSpeed: Double?
    /// The belt has reported something or fell silent.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private let live: LiveWalk

    /// `open` is a walk that goes on after iOS has closed the app.
    init(belt: any WalkBelt, body: BodyData, open: BeltWalk? = nil) {
        self.belt = belt
        live = LiveWalk(isDemo: belt.isDemo, isManual: belt.isManual, continues: open != nil)
        walk = open ?? BeltWalk(body: body)
        belt.onData = { [weak self] data in
            MainActor.assumeIsolated { self?.received(data) }
        }
        belt.onSilence = { [weak self] in
            MainActor.assumeIsolated {
                self?.updateActivity()
                self?.onChange?()
            }
        }
        StopBeltIntent.stop = { [weak self] in self?.halt() }
    }

    var isDemo: Bool { belt.isDemo }
    var isManual: Bool { belt.isManual }
    var manualBelt: ManualBelt? { belt as? ManualBelt }
    /// Only a walk on the connected treadmill can not be replaced: once that runs, its stop button has to be on the screen.
    var givesWay: Bool { isDemo || isManual }
    /// Empty in the demo, its steps are not real.
    var realSegments: [WalkSegment] { isDemo ? [] : walk.segments }
    /// Nil if it was too short to keep.
    var record: WalkRecord? { walk.record == nil ? nil : summary }
    /// Also of a walk that is too short to keep.
    var summary: WalkRecord? {
        if isDemo { return walk.demoSummary(end: .now) }
        var record = walk.summary
        if isManual { record?.source = .manual }
        return record
    }
    var speed: Double { wantedSpeed ?? belt.speed }
    var isWalking: Bool { belt.isReady && belt.isMoving && (walk.isCounting || isManual) }

    private func received(_ data: TreadmillData) {
        guard let speed = data.speed else { return }
        walk.received(seconds: data.seconds, speed: speed, now: belt.clock)
        updateActivity()
        // After a long time in the background it reports hundreds of parts at once.
        if !isManual { onChange?() }
    }

    /// Dynamic Island and Lock Screen.
    private func updateActivity(now: Date = .now) {
        let phase: WalkStatus.Phase = !belt.isReady ? .disconnected : isWalking ? .walking : belt.isMoving ? .starting : .paused
        live.show(WalkStatus(phase: phase, steps: walk.steps, speed: belt.speed, kilometers: walk.kilometers,
                             calories: walk.calories, seconds: walk.seconds, now: now), now: now)
    }

    func start() {
        // The end waits for a belt that stands, a new start calls it off.
        isEnding = false
        stopWatching()
        belt.startBelt()
        // Already now, because it cannot begin once the app is swiped away.
        updateActivity()
        manualChanged()
    }

    func halt() {
        sending?.cancel()
        wantedSpeed = nil
        belt.stopBelt()
        manualChanged()
    }

    /// A tap must be kept at once, iOS may stop the app right after it.
    private func manualChanged() {
        if isManual { onChange?() }
    }

    /// Returns true if there is nothing to wait for.
    func end() -> Bool {
        guard belt.isReady, belt.isMoving else { return true }
        // Nothing has to slow down.
        if isManual {
            halt()
            return true
        }
        isEnding = true
        halt()
        watchSlowDown()
        return false
    }

    /// Has its own clock, because a belt that falls silent must not keep the stop button away.
    private func watchSlowDown() {
        stopWatching()
        let begin = SlowDown(speed: belt.speed, now: .now)
        isSlowingDown = true
        watching = Task { [weak self] in
            var slowDown = begin
            while true {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }
                let isWorking = slowDown.isWorking(speed: belt.speed, now: .now) && belt.message == nil
                if isSlowingDown != isWorking { isSlowingDown = isWorking }
            }
        }
    }

    private func stopWatching() {
        watching?.cancel()
        isSlowingDown = false
    }

    func close() {
        sending?.cancel()
        stopWatching()
        belt.onData = nil
        belt.onSilence = nil
        StopBeltIntent.stop = nil
        live.end()
        onChange = nil
    }

    func changeSpeed(by steps: Int) {
        setSpeed(WalkMath.changed(speed, by: steps))
    }

    /// Waits a moment, so that holding the button sends one command and not twenty.
    /// Without a connection there is nothing to send, and the speed can be set at any time.
    func setSpeed(_ speed: Double) {
        guard isWalking || isManual, !isEnding, let range = belt.speedRange else { return }
        let speed = min(range.upperBound, max(range.lowerBound, speed))
        if isManual {
            belt.setSpeed(speed)
            return manualChanged()
        }
        wantedSpeed = speed
        sending?.cancel()
        sending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.belt.setSpeed(speed)
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.wantedSpeed = nil
        }
    }
}
