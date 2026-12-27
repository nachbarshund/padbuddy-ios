import Foundation

/// What a real walk becomes in Apple Health. Knows nothing about HealthKit.
struct HealthPlan: Equatable {
    struct Sample: Equatable {
        var start: Date
        var end: Date
        var meters: Double
        var calories: Double
    }

    var start: Date
    var end: Date
    /// At most a minute each, so Health can show how the walk went.
    var samples: [Sample]
    var pauses: [DateInterval]

    /// Nil for demo walks, they must never reach Health.
    init?(_ record: WalkRecord) {
        guard record.isReal, let segments = record.segments?.filter({ $0.end > $0.start }).sorted(by: { $0.start < $1.start }),
              let first = segments.first, let last = segments.last else { return nil }
        start = first.start
        end = last.end
        samples = segments.flatMap(Self.minutes)
        // Values arrive about every second, a shorter gap is no pause.
        pauses = zip(segments, segments.dropFirst()).compactMap { before, after in
            after.start.timeIntervalSince(before.end) > 3 ? DateInterval(start: before.end, end: after.start) : nil
        }
    }

    private static func minutes(of segment: WalkSegment) -> [Sample] {
        let seconds = segment.end.timeIntervalSince(segment.start)
        let count = Int((seconds / 60).rounded(.up))
        let length = seconds / Double(count)
        return (0..<count).map { index in
            let start = segment.start.addingTimeInterval(length * Double(index))
            let end = index == count - 1 ? segment.end : start.addingTimeInterval(length)
            return Sample(start: start, end: end, meters: segment.kilometers * 1000 / Double(count), calories: segment.calories / Double(count))
        }
    }

    /// Another app or the watch recorded the same walk: at least a minute in common, or half of a very short walk.
    func isCovered(from otherStart: Date, to otherEnd: Date) -> Bool {
        let common = min(end, otherEnd).timeIntervalSince(max(start, otherStart))
        return common > 0 && common >= min(60, end.timeIntervalSince(start) / 2)
    }
}
