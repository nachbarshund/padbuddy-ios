import Foundation
import Observation

/// Runs a walk against the clock. In the demo no belt, no sensor and no Health is involved, and time can pass faster.
@MainActor
@Observable
final class WalkRunner: Identifiable {
    /// 45 minutes pass in 45 seconds.
    nonisolated static let timeLapse = 60.0

    private(set) var walk: Walk
    private(set) var isPaused = false
    private let pace: Double
    private var lastTick: Date
    private var timer: Timer?

    init(walk: Walk, pace: Double = WalkRunner.timeLapse, now: Date = .now) {
        self.walk = walk
        self.pace = pace
        lastTick = now
    }

    func start() {
        guard timer == nil else { return }
        lastTick = .now
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Uses the real time since the last tick, so nothing is lost while the app was in the background.
    func tick(now: Date = .now) {
        let passed = now.timeIntervalSince(lastTick)
        lastTick = now
        if !isPaused { walk.advance(by: passed * pace) }
    }

    func togglePause(now: Date = .now) {
        tick(now: now)
        isPaused.toggle()
    }

    func setSpeed(_ speed: Double, now: Date = .now) {
        tick(now: now)
        walk.speed = speed
    }

    func changeSpeed(by steps: Int, now: Date = .now) {
        setSpeed(WalkMath.changed(walk.speed, by: steps), now: now)
    }

    /// Ends the walk. Nil if it was too short to keep.
    func finish(now: Date = .now) -> WalkRecord? {
        tick(now: now)
        stop()
        return walk.seconds >= 30 ? WalkRecord(walk, end: now) : nil
    }
}
