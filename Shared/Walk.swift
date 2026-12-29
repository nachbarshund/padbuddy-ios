import Foundation

/// A walk while it runs. Knows nothing about clocks: someone tells it how much time has passed.
struct Walk: Equatable {
    var speed: Double
    let body: BodyData

    private(set) var seconds = 0.0
    private(set) var steps = 0.0
    private(set) var kilometers = 0.0
    private(set) var calories = 0.0

    init(speed: Double, body: BodyData) {
        self.speed = speed
        self.body = body
    }

    var averageSpeed: Double { seconds > 0 ? kilometers / (seconds / 3600) : speed }

    /// Adds time at the current speed.
    mutating func advance(by passed: Double) {
        guard passed > 0 else { return }
        let minutes = passed / 60
        seconds += passed
        steps += WalkMath.steps(speed: speed, minutes: minutes, body: body)
        kilometers += WalkMath.kilometers(speed: speed, minutes: minutes)
        calories += WalkMath.activeCalories(speed: speed, minutes: minutes, body: body)
    }
}

/// A walk has no goal, it runs until someone ends it. So the ring counts laps: once around is a thousand steps.
enum Lap {
    static let steps = 1000.0

    static func progress(_ steps: Double) -> Double { steps.truncatingRemainder(dividingBy: Self.steps) / Self.steps }
}

/// A part of a real walk with real times: one speed, at most about a minute. Between two parts the belt stood.
struct WalkSegment: Codable, Equatable, Hashable {
    var start: Date
    var end: Date
    var speed: Double
    var steps: Double
    var kilometers: Double
    var calories: Double
}

/// A finished walk.
struct WalkRecord: Codable, Identifiable, Equatable, Hashable {
    enum Source: String, Codable {
        case demo, belt
        /// Without a connection, the user has set the speed.
        case manual
    }

    var id = UUID()
    var start: Date
    var seconds: Double
    var speed: Double
    var steps: Double
    var kilometers: Double
    var calories: Double
    /// Missing in walks from before 0.6.0, all of them were demos.
    var source: Source?
    /// Only for real walks.
    var segments: [WalkSegment]?

    var isReal: Bool { source == .belt || source == .manual }
    /// `seconds` leaves out the breaks.
    var end: Date { segments?.last?.end ?? start.addingTimeInterval(seconds) }
    var minutes: Double { seconds / 60 }
    var cadence: Double { minutes > 0 ? steps / minutes : 0 }
    var stepLengthCm: Double { steps > 0 ? kilometers * 100_000 / steps : 0 }
}

extension WalkRecord {
    init(_ walk: Walk, end: Date) {
        self.init(start: end.addingTimeInterval(-walk.seconds), seconds: walk.seconds, speed: walk.averageSpeed,
                  steps: walk.steps, kilometers: walk.kilometers, calories: walk.calories, source: .demo)
    }
}
