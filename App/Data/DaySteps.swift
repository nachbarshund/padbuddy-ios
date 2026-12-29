import Foundation

/// About how many steps it is today: what Apple Health has, and what is still missing there from today's walks.
/// Knows nothing about HealthKit.
///
/// iPhone and watch may count during a walk, and afterwards PadBuddy adds the missing steps to Health itself. So a walk only
/// brings along what Health does not have for its time yet. That way nothing counts twice, whenever Health catches up.
struct DaySteps: Equatable {
    /// A real walk, as far as it belongs to the day.
    struct Part: Equatable {
        var steps: Double
        /// Without the breaks, because steps during a break are not from the belt.
        var times: [DateInterval]
        /// Stays the same while the walk goes on and after it was saved.
        var start: Date { times[0].start }

        init?(_ segments: [WalkSegment], since midnight: Date) {
            let segments = segments.filter { $0.start >= midnight && $0.end > $0.start }
            guard !segments.isEmpty else { return nil }
            steps = segments.reduce(0) { $0 + $1.steps }
            times = segments.reduce(into: []) { times, segment in
                // Values arrive about every second, a shorter gap is no break.
                if let last = times.last, segment.start.timeIntervalSince(last.end) <= 3 {
                    times[times.count - 1] = DateInterval(start: last.start, end: max(last.end, segment.end))
                } else {
                    times.append(DateInterval(start: segment.start, end: segment.end))
                }
            }
        }
    }

    var midnight: Date
    /// The whole day in Health, with everything merged.
    var health: Double
    /// What of that lies within each walk, by its start. A walk that is not in here began after Health was read.
    var counted: [Date: Double]

    /// Demo walks have no part in it.
    static func parts(of records: [WalkRecord], live: [WalkSegment], since midnight: Date) -> [Part] {
        (records.filter(\.isReal).compactMap(\.segments) + [live]).compactMap { Part($0, since: midnight) }
    }

    func total(_ records: [WalkRecord], live: [WalkSegment]) -> Double {
        Self.parts(of: records, live: live, since: midnight).reduce(health) { $0 + max(0, $1.steps - (counted[$1.start] ?? 0)) }
    }

    static func text(_ steps: Double) -> String { "Heute insgesamt ca. \(Format.whole(steps))" }

    /// Inside the ring of a walk.
    static func ringText(_ steps: Double) -> String { "Heute ca. \(Format.whole(steps)) Schritte" }

    /// Made up for the demo. The screen carries "DEMO".
    static func example(_ steps: Double) -> Double { 4200 + steps }
}
