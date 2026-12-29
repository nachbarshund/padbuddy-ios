import Foundation
import Observation

/// The walks and the body data on this iPhone. The demo starts with a few made-up walks.
@MainActor
@Observable
final class WalkStore {
    private(set) var records: [WalkRecord] { didSet { save(records, "records") } }
    var body: BodyData { didSet { save(body, "body") } }
    /// Nobody has entered height and weight yet, so the estimates use values nobody confirmed.
    private(set) var needsSetup: Bool
    /// Needs a workout session on the watch, see `PulseRule`.
    var measuresPulse: Bool { didSet { defaults.set(measuresPulse, forKey: "measuresPulse") } }
    /// Off hides everything made up: the demo treadmill, the demo walks and the badge.
    var showsDemo: Bool { didSet { defaults.set(showsDemo, forKey: "showsDemo") } }
    /// The last one set without a connection, the next walk begins with it.
    var manualSpeed: Double { didSet { defaults.set(manualSpeed, forKey: "manualSpeed") } }
    /// The open walk without a connection. No Bluetooth keeps the app alive then, so iOS may close it at any time.
    @ObservationIgnored var manualWalk: ManualWalk? {
        didSet { if let manualWalk { save(manualWalk, "manualWalk") } else { defaults.removeObject(forKey: "manualWalk") } }
    }
    var usesTimeLapse: Bool { didSet { defaults.set(usesTimeLapse, forKey: "timeLapse") } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, now: Date = .now) {
        self.defaults = defaults
        func load<T: Decodable>(_ key: String) -> T? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        let body = load("body") ?? BodyData()
        self.body = body
        needsSetup = defaults.object(forKey: "body") == nil
        measuresPulse = defaults.object(forKey: "measuresPulse") as? Bool ?? true
        showsDemo = defaults.object(forKey: "showsDemo") as? Bool ?? true
        manualSpeed = defaults.object(forKey: "manualSpeed") as? Double ?? 3
        manualWalk = load("manualWalk")
        usesTimeLapse = defaults.object(forKey: "timeLapse") as? Bool ?? false
        records = load("records") ?? Self.examples(body: body, now: now)
    }

    /// Walks that are already saved keep their values.
    func finishSetup(_ body: BodyData, now: Date = .now) {
        self.body = body
        // Also if the suggested values were right, otherwise the question would come back.
        save(body, "body")
        needsSetup = false
        // The examples were made up with the suggested values. Not saved, so they stay in the current week.
        if defaults.object(forKey: "records") == nil {
            records = Self.examples(body: body, now: now)
            defaults.removeObject(forKey: "records")
        }
    }

    /// After the first real walk the made-up ones are no longer counted.
    var hasRealWalks: Bool { records.contains(where: \.isReal) }
    /// The overview shows made-up values and has to say so.
    var showsDemoWalks: Bool { showsDemo && !hasRealWalks }
    private var shown: [WalkRecord] { showsDemoWalks ? records : records.filter(\.isReal) }

    var latest: WalkRecord? { recent(1).first }

    /// Newest first. Either only real walks or, before the first one and unless the demo is hidden, only demos.
    func recent(_ count: Int = 5) -> [WalkRecord] { Array(shown.sorted { $0.start > $1.start }.prefix(count)) }

    func record(_ id: UUID) -> WalkRecord? { records.first { $0.id == id } }

    func add(_ record: WalkRecord) { records.append(record) }

    func delete(_ id: UUID) { records.removeAll { $0.id == id } }

    func resetExamples(now: Date = .now) { records = records.filter(\.isReal) + Self.examples(body: body, now: now) }

    /// Steps per day of the week that contains `now`, Monday first.
    func week(of now: Date = .now, calendar: Calendar = .current) -> [Day] {
        var calendar = calendar
        calendar.firstWeekday = 2
        guard let monday = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"].enumerated().compactMap { offset, name in
            guard let date = calendar.date(byAdding: .day, value: offset, to: monday) else { return nil }
            let steps = shown.filter { calendar.isDate($0.start, inSameDayAs: date) }.reduce(0) { $0 + $1.steps }
            return Day(name: name, steps: steps, isToday: calendar.isDate(date, inSameDayAs: now))
        }
    }

    struct Day: Identifiable, Equatable {
        var name: String
        var steps: Double
        var isToday: Bool
        var id: String { name }
    }

    /// Yesterday and every second day before, so today stays free for the first own walk.
    static func examples(body: BodyData, now: Date, calendar: Calendar = .current) -> [WalkRecord] {
        [(days: 1, minutes: 45, speed: 4.0), (3, 45, 4.2), (5, 30, 3.8), (7, 60, 4.0)].compactMap { example in
            guard let day = calendar.date(byAdding: .day, value: -example.days, to: now),
                  let start = calendar.date(bySettingHour: 14, minute: 0, second: 0, of: day) else { return nil }
            var walk = Walk(speed: example.speed, body: body)
            for _ in 0..<example.minutes { walk.advance(by: 60) }
            return WalkRecord(walk, end: start.addingTimeInterval(walk.seconds))
        }
    }

    private func save(_ value: some Encodable, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
