import Foundation

/// Watches a belt that got a stop at the end of a walk. As long as it really gets slower, nobody needs a button.
/// As soon as it does not, the stop has to come back on the screen.
struct SlowDown: Equatable {
    /// The stop is sent again after 2 and 4 seconds, this leaves the first repetition time to work.
    static let patience = 5.0

    private var lowest: Double
    private var lastProgress: Date

    init(speed: Double, now: Date) {
        lowest = speed
        lastProgress = now
    }

    /// Returns false if the belt has not become slower for too long.
    mutating func isWorking(speed: Double, now: Date) -> Bool {
        if speed < lowest {
            lowest = speed
            lastProgress = now
        }
        return now.timeIntervalSince(lastProgress) < Self.patience
    }
}

/// A real walk, measured by the treadmill or, without a connection, by `ManualBelt`. Its own clock decides how long it ran, so nothing is lost
/// if messages arrive late or the connection was gone for a moment. The belt only knows whole seconds and steps of
/// 10 meters, so the distance comes from speed and time. Steps and calories are estimates.
struct BeltWalk: Codable, Equatable {
    let body: BodyData

    private(set) var segments: [WalkSegment] = []
    private(set) var seconds = 0.0
    /// The belt runs and its clock ticks. Not yet during the countdown before a start.
    private(set) var isCounting = false
    private var beltSeconds: Int?
    private var lastData: Date?

    init(body: BodyData) {
        self.body = body
    }

    var steps: Double { segments.reduce(0) { $0 + $1.steps } }
    var kilometers: Double { segments.reduce(0) { $0 + $1.kilometers } }
    var calories: Double { segments.reduce(0) { $0 + $1.calories } }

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

    /// Shorter walks are only shown at their end and not saved.
    static let shortest = 30.0

    /// Nil if it was too short to keep.
    var record: WalkRecord? { seconds >= Self.shortest ? summary : nil }

    /// What the end shows, also of a very short walk. Nil if nobody has walked at all.
    var summary: WalkRecord? {
        guard seconds > 0, let start = segments.first?.start else { return nil }
        return WalkRecord(start: start, seconds: seconds, speed: kilometers / (seconds / 3600), steps: steps,
                          kilometers: kilometers, calories: calories, source: .belt, segments: segments)
    }

    /// The same walk from the simulated belt. Without segments, and marked, so it can never reach Apple Health.
    /// Its clock may have run faster, so the times are counted back from the real end.
    func demoSummary(end: Date) -> WalkRecord? {
        guard var record = summary else { return nil }
        record.source = .demo
        record.segments = nil
        record.start = end.addingTimeInterval(-record.seconds)
        return record
    }
}
