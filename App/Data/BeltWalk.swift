import Foundation

/// A real walk, measured by the treadmill. Its own clock decides how long it ran, so nothing is lost
/// if messages arrive late or the connection was gone for a moment. The belt only knows whole seconds and steps of
/// 10 meters, so the distance comes from speed and time. Steps and calories are estimates.
struct BeltWalk: Equatable {
    var goalMinutes: Int
    let body: BodyData

    private(set) var segments: [WalkSegment] = []
    private(set) var seconds = 0.0
    /// The belt runs and its clock ticks. Not yet during the countdown before a start.
    private(set) var isCounting = false
    private var beltSeconds: Int?
    private var lastData: Date?

    init(goalMinutes: Int, body: BodyData) {
        self.goalMinutes = goalMinutes
        self.body = body
    }

    var steps: Double { segments.reduce(0) { $0 + $1.steps } }
    var kilometers: Double { segments.reduce(0) { $0 + $1.kilometers } }
    var calories: Double { segments.reduce(0) { $0 + $1.calories } }
    var goalSeconds: Double { Double(goalMinutes) * 60 }
    var remainingSeconds: Double { max(0, goalSeconds - seconds) }
    var progress: Double { min(1, seconds / goalSeconds) }

    /// One message from the belt. The first one only sets the clock.
    mutating func received(seconds counter: Int?, speed: Double, now: Date) {
        defer {
            beltSeconds = counter
            lastData = now
        }
        guard let lastData else { return }
        let sinceLast = max(0, now.timeIntervalSince(lastData))
        var passed: Double
        if let counter, let beltSeconds {
            // The belt starts at zero again after every stop.
            passed = Double(counter >= beltSeconds ? counter - beltSeconds : counter)
        } else {
            passed = sinceLast <= 5 ? sinceLast : 0
        }
        // Nobody knows the speed during a long gap, so it is left out.
        passed = sinceLast <= 60 ? min(passed, sinceLast + 2) : 0
        guard speed > 0 else {
            isCounting = false
            return
        }
        guard passed > 0 else { return }
        isCounting = true
        add(passed, speed: speed, now: now)
    }

    /// A new segment for every speed, after every gap and at least every minute.
    private mutating func add(_ passed: Double, speed: Double, now: Date) {
        seconds += passed
        var start = now.addingTimeInterval(-passed)
        var segment: WalkSegment?
        if let last = segments.last {
            if start.timeIntervalSince(last.end) < 3 {
                start = last.end
                if last.speed == speed, now.timeIntervalSince(last.start) <= 60 { segment = segments.removeLast() }
            }
        }
        var current = segment ?? WalkSegment(start: start, end: now, speed: speed, steps: 0, kilometers: 0, calories: 0)
        current.end = max(now, current.start)
        current.steps += WalkMath.steps(speed: speed, minutes: passed / 60, body: body)
        current.kilometers += WalkMath.kilometers(speed: speed, minutes: passed / 60)
        current.calories += WalkMath.activeCalories(speed: speed, minutes: passed / 60, body: body)
        segments.append(current)
    }

    /// Nil if it was too short to keep.
    var record: WalkRecord? {
        guard seconds >= 30, let start = segments.first?.start else { return nil }
        return WalkRecord(start: start, seconds: seconds, goalMinutes: goalMinutes, speed: kilometers / (seconds / 3600), steps: steps,
                          kilometers: kilometers, calories: calories, pulse: nil, source: .belt, segments: segments)
    }
}
