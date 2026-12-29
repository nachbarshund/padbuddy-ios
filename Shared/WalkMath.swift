import Foundation

/// Height and weight, needed to estimate steps and calories.
struct BodyData: Codable, Equatable {
    var heightCm = 180.0
    var weightKg = 80.0

    static let heights = 120.0...220.0
    static let weights = 35.0...200.0
}

/// Steps and calories from speed and time, the same formula as in the web app (walking-pad-step-calculator).
/// All results are estimates, without incline.
enum WalkMath {
    static let speeds = 1.0...20.0
    static let speedStep = 0.1

    /// Speed in km/h and the step length as a share of the height, linear in between.
    private static let stepLengths: [(speed: Double, factor: Double)] = [
        (1, 0.30), (3, 0.37), (5, 0.43), (6.5, 0.50), (8, 0.58), (10, 0.65), (12, 0.72), (15, 0.80), (20, 0.88)
    ]

    static func stepFactor(speed: Double) -> Double {
        guard speed > stepLengths[0].speed else { return stepLengths[0].factor }
        for (low, high) in zip(stepLengths, stepLengths.dropFirst()) where speed <= high.speed {
            return low.factor + (high.factor - low.factor) * (speed - low.speed) / (high.speed - low.speed)
        }
        return stepLengths[stepLengths.count - 1].factor
    }

    static func stepLengthCm(speed: Double, body: BodyData) -> Double {
        body.heightCm * stepFactor(speed: speed)
    }

    static func kilometers(speed: Double, minutes: Double) -> Double {
        speed * minutes / 60
    }

    static func steps(speed: Double, minutes: Double, body: BodyData) -> Double {
        kilometers(speed: speed, minutes: minutes) * 100_000 / stepLengthCm(speed: speed, body: body)
    }

    /// Active calories (ACSM): walking up to 6 km/h, running from 8 km/h, mixed in between.
    static func activeCalories(speed: Double, minutes: Double, body: BodyData) -> Double {
        let running = min(1, max(0, (speed - 6) / 2))
        let activeOxygen = (0.1 + 0.1 * running) * speed * 1000 / 60 // ml per kg and minute
        return activeOxygen * body.weightKg * minutes * 5 / 1000
    }

    /// One tap on plus or minus, kept inside the range and free of rounding dust.
    static func changed(_ speed: Double, by steps: Int) -> Double {
        let next = ((speed + Double(steps) * speedStep) * 10).rounded() / 10
        return min(speeds.upperBound, max(speeds.lowerBound, next))
    }
}
