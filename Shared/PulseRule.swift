import Foundation

/// When the watch measures the pulse. For that it needs a workout session, and while one runs the system itself writes active energy
/// and exercise minutes to Health. So it only runs during a real walk, never in the demo, and never longer than the walk.
struct PulseRule: Equatable {
    enum Action: Equatable { case run, pause, end }

    /// The iPhone has opened the watch app for a walk, but its state has not arrived yet.
    static let patience = 60.0
    /// Without a word from the iPhone nobody knows if the walk goes on.
    static let longestSilence = 300.0
    /// A walk that was left open must not drain the battery.
    static let longestBreak = 600.0
    /// The sensor delivers every few seconds. An older value is no longer the current pulse.
    static let freshness = 30.0

    private var lastMoving: Date?

    /// `started` is nil as long as nothing is measured.
    mutating func action(for snapshot: WalkSnapshot?, answered: Date, started: Date?, now: Date = .now) -> Action {
        if let started, answered < started, now.timeIntervalSince(started) < Self.patience { return .run }
        guard let snapshot, !snapshot.isMadeUp, snapshot.measuresPulse == true, snapshot.hasWalk,
              now.timeIntervalSince(answered) < Self.longestSilence else {
            lastMoving = nil
            return .end
        }
        if snapshot.isMoving { lastMoving = now }
        guard let lastMoving, now.timeIntervalSince(lastMoving) < Self.longestBreak else { return .end }
        // If only the connection is lost, the belt probably still runs.
        return snapshot.state == .paused || snapshot.state == .ready ? .pause : .run
    }
}
