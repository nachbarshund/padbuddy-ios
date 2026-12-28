import Foundation

/// Which steps PadBuddy writes to Apple Health, so that it shows the walk once and in full. Knows nothing about HealthKit.
///
/// Where samples of several sources overlap, Health counts only the source with the higher priority. So there are two ways:
/// `gaps` puts only the missing steps into the time in which nobody else has counted. But a watch at rest on the handle may
/// count a little all the time, then there is no room. `whole` writes all steps of the walk: with PadBuddy on top Health takes
/// these instead of the others, otherwise it takes the others, but never both. The order cannot be read, only the sum afterwards.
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
        /// Written by PadBuddy. Health may not count all of it, see `gained`.
        var added: Int
        /// What Health shows for the time of the walk after that, with everything merged.
        var total: Int
        /// The user took the added steps out again, so they stay out.
        var isRemoved = false
        /// Both ways were tried and the better one was kept. Nil in reports from before 0.16.1.
        var isSettled: Bool?

        private var goal: Int { max(calculated, counted) }
        private var tolerance: Int { max(5, calculated / 50) }
        /// What Health shows more because of PadBuddy.
        var gained: Int { max(0, total - counted) }
        /// What Health shows less than was walked.
        var short: Int { max(0, goal - total) }
        var isShort: Bool { short > tolerance }
        var isOver: Bool { total - goal > tolerance }

        /// Too many steps are worse than too few.
        func isBetter(than other: Report) -> Bool {
            if isOver != other.isOver { return !isOver }
            return abs(total - goal) < abs(other.total - other.goal)
        }
    }

    static func gaps(plan: HealthPlan, calculated: Int, counted: Int, others: [DateInterval]) -> HealthSteps {
        HealthSteps(plan: plan, missing: calculated - counted, others: others)
    }

    /// Nothing if the others have counted enough already.
    static func whole(plan: HealthPlan, calculated: Int, counted: Int) -> HealthSteps {
        HealthSteps(plan: plan, missing: counted < calculated ? calculated : 0, others: [])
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
