import Foundation

/// What the Live Activity shows of a running walk.
struct WalkStatus: Codable, Hashable {
    enum Phase: String, Codable { case starting, walking, paused, disconnected }

    var phase: Phase
    var steps: Int
    var speed: Double
    var kilometers: Double
    var calories: Int
    var seconds: Int
    /// Only while walking: the system lets a clock run from here, so it ticks without updates.
    var clockStart: Date?

    init(phase: Phase, steps: Double, speed: Double, kilometers: Double, calories: Double, seconds: Double, now: Date) {
        self.phase = phase
        self.steps = Int(steps.rounded())
        self.speed = (speed * 10).rounded() / 10
        self.kilometers = (kilometers * 100).rounded() / 100
        self.calories = Int(calories.rounded())
        self.seconds = Int(seconds)
        clockStart = phase == .walking ? now.addingTimeInterval(-seconds) : nil
    }

    /// From then on the numbers count as outdated, because the app no longer reports.
    func staleDate(now: Date) -> Date? {
        switch phase {
        case .starting, .walking: now.addingTimeInterval(30)
        case .paused: now.addingTimeInterval(600)
        case .disconnected: nil
        }
    }
}

/// The belt reports every second, but iOS may hold back an app that updates too often in the background.
/// Lets a new phase or speed through at once and everything else only every few seconds.
struct WalkStatusPacer {
    static let interval = 5.0
    /// Without any change, only to show that the numbers are still current.
    static let refresh = 15.0

    private var sent: (status: WalkStatus, date: Date)?

    /// Returns what to send now, if anything.
    mutating func next(_ status: WalkStatus, now: Date) -> WalkStatus? {
        guard let sent else { return send(status, now: now) }
        var status = status
        // The belt counts whole seconds. Without this the clock would jump back and forth.
        if let start = status.clockStart, let old = sent.status.clockStart, abs(start.timeIntervalSince(old)) < 2 { status.clockStart = old }
        let isUrgent = status.phase != sent.status.phase || status.speed != sent.status.speed
        let wait = isUrgent ? 0 : status != sent.status ? Self.interval : Self.refresh
        return now.timeIntervalSince(sent.date) >= wait ? send(status, now: now) : nil
    }

    private mutating func send(_ status: WalkStatus, now: Date) -> WalkStatus {
        sent = (status, now)
        return status
    }
}
