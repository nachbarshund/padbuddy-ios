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
    /// Shown until the belt reports its new speed.
    private var wantedSpeed: Double?
    /// The belt has reported something or fell silent.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private let live: LiveWalk

    init(belt: any WalkBelt, body: BodyData) {
        self.belt = belt
        live = LiveWalk(isDemo: belt.isDemo)
        walk = BeltWalk(body: body)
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
    /// Empty in the demo, its steps are not real.
    var realSegments: [WalkSegment] { isDemo ? [] : walk.segments }
    /// Nil if it was too short to keep.
    var record: WalkRecord? { isDemo ? walk.demoRecord(end: .now) : walk.record }
    var speed: Double { wantedSpeed ?? belt.speed }
    var isWalking: Bool { belt.isReady && belt.isMoving && walk.isCounting }

    private func received(_ data: TreadmillData) {
        guard let speed = data.speed else { return }
        walk.received(seconds: data.seconds, speed: speed, now: belt.clock)
        updateActivity()
        onChange?()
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
        belt.startBelt()
        // Already now, because it cannot begin once the app is swiped away.
        updateActivity()
    }

    func halt() {
        sending?.cancel()
        wantedSpeed = nil
        belt.stopBelt()
    }

    /// Returns true if there is nothing to wait for.
    func end() -> Bool {
        guard belt.isReady, belt.isMoving else { return true }
        isEnding = true
        halt()
        return false
    }

    func close() {
        sending?.cancel()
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
    func setSpeed(_ speed: Double) {
        guard isWalking, !isEnding, let range = belt.speedRange else { return }
        let speed = min(range.upperBound, max(range.lowerBound, speed))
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
