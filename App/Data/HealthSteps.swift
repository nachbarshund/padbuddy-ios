import Foundation

/// Which steps PadBuddy adds to Apple Health: only what iPhone and watch missed. Knows nothing about HealthKit.
///
/// Where samples of several sources overlap, Health counts only the source with the higher priority. Added steps would be
/// lost there, or push out the ones of the watch. So they only go into the time in which nobody else has counted.
struct HealthSteps: Equatable {
    struct Sample: Equatable {
        var start: Date
        var end: Date
        var steps: Int
    }

    /// What was found and written, kept for every walk.
    struct Report: Codable, Equatable {
        var calculated: Int
        /// By iPhone, watch and other apps, without PadBuddy.
        var counted: Int
        var added: Int
        /// What Health shows for the time of the walk after that, with everything merged.
        var total: Int
        /// The user took the added steps out again, so they stay out.
        var isRemoved = false

        var missing: Int { max(0, calculated - counted) }
        /// Could not be added, because others counted all the time.
        var left: Int { max(0, missing - added) }
        /// Health shows clearly something else than it should. Others may have counted more.
        var isOff: Bool { abs(total - max(calculated, counted)) > max(5, calculated / 50) }
    }

    /// Nobody walks faster on a treadmill.
    static let highestRate = 3.0

    var samples: [Sample]
    var added: Int { samples.reduce(0) { $0 + $1.steps } }

    init(plan: HealthPlan, missing: Int, others: [DateInterval]) {
        samples = []
        guard missing > 0 else { return }
        let free = plan.samples.flatMap { Self.free(from: $0.start, to: $0.end, without: others) }
        let seconds = free.reduce(0) { $0 + $1.duration }
        guard seconds > 0 else { return }
        let rate = min(Self.highestRate, Double(missing) / seconds)
        // Whole steps, without losing any to rounding.
        var passed = 0.0
        var given = 0
        for interval in free {
            passed += interval.duration
            let steps = Int((passed * rate + 0.001).rounded(.down)) - given
            guard steps > 0 else { continue }
            given += steps
            samples.append(Sample(start: interval.start, end: interval.end, steps: steps))
        }
    }

    /// What is left of a time without the others, down to a second.
    private static func free(from start: Date, to end: Date, without others: [DateInterval]) -> [DateInterval] {
        var result: [DateInterval] = []
        var position = start
        for other in others.sorted(by: { $0.start < $1.start }) where other.end > start && other.start < end {
            if other.start.timeIntervalSince(position) >= 1 { result.append(DateInterval(start: position, end: other.start)) }
            position = max(position, other.end)
        }
        if end.timeIntervalSince(position) >= 1 { result.append(DateInterval(start: position, end: end)) }
        return result
    }
}
