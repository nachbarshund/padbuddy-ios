import Foundation

/// About how many steps it is today: what Apple Health has, and what is still missing there from today's walks.
/// Knows nothing about HealthKit.
///
/// iPhone and watch may count during a walk, and afterwards PadBuddy adds the missing steps to Health itself. So a walk only
/// brings along what Health does not have for its time yet. That way nothing counts twice, whenever Health catches up.
struct DaySteps: Codable, Equatable {
    /// A real walk, as far as it belongs to the day.
    struct Part: Codable, Equatable {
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
    /// When Health was read. Nil only in tests.
    var read: Date?

    /// Demo walks have no part in it.
    static func parts(of records: [WalkRecord], live: [WalkSegment], since midnight: Date) -> [Part] {
        (records.filter(\.isReal).compactMap(\.segments) + [live]).compactMap { Part($0, since: midnight) }
    }

    func total(_ records: [WalkRecord], live: [WalkSegment]) -> Double {
        total(Self.parts(of: records, live: live, since: midnight))
    }

    func total(_ parts: [Part]) -> Double {
        parts.filter { $0.start >= midnight }.reduce(health) { $0 + max(0, $1.steps - (counted[$1.start] ?? 0)) }
    }

    static func text(_ steps: Double) -> String { "Heute insgesamt ca. \(Format.whole(steps))" }

    /// Inside the ring of a walk.
    /// The calendar beside it stands for today.
    static func ringText(_ steps: Double) -> String { "ca. \(Format.whole(steps)) Schritte" }

    /// Made up for the demo. The screen carries "DEMO".
    static func example(_ steps: Double) -> Double { 4200 + steps }
}

/// What the app leaves for the widget. The widget cannot ask the app, and Health is closed for both while the iPhone is locked.
struct StepsNote: Codable, Equatable {
    var day: DaySteps
    /// Today's walks, because Health may not have all their steps yet.
    var parts: [DaySteps.Part]
    /// The total was right at this time.
    var date: Date

    var steps: Double { day.total(parts) }

    /// Yesterday's steps say nothing about today.
    func isCurrent(at now: Date, calendar: Calendar = .current) -> Bool { calendar.isDate(day.midnight, inSameDayAs: now) }

    /// Two write the note, app and widget. The later reading of Health wins, so the number never jumps back.
    static func newer(_ one: DaySteps?, _ other: DaySteps?) -> DaySteps? {
        guard let one, let other else { return one ?? other }
        return (other.read ?? .distantPast) > (one.read ?? .distantPast) ? other : one
    }
}

/// iOS allows a widget about 40 to 70 updates a day while the app is not open, so a walk may not use them up.
struct StepsPacer {
    static let interval = 300.0

    private var sent: (steps: Int, date: Date)?

    /// At the end of a walk and when the app is left, the widget should be right at once.
    mutating func isDue(_ steps: Double, now: Date, isUrgent: Bool) -> Bool {
        let steps = Int(steps.rounded())
        if let sent, sent.steps == steps || (!isUrgent && now.timeIntervalSince(sent.date) < Self.interval) { return false }
        sent = (steps, now)
        return true
    }
}
