import Foundation
import HealthKit

/// Where app and widget share the steps of today. The app group must be registered at Apple for both bundle IDs.
enum StepsBoard {
    static let group = "group.com.zotter.padbuddy"
    /// Names the widget. A new name would remove it from the screens of everyone who has it.
    static let widgetKind = "DaySteps"
    private static let key = "stepsNote"

    /// Readable while the iPhone is locked, unlike Health.
    static var note: StepsNote? {
        get {
            UserDefaults(suiteName: group)?.data(forKey: key).flatMap { try? JSONDecoder().decode(StepsNote.self, from: $0) }
        }
        set {
            let defaults = UserDefaults(suiteName: group)
            if let data = newValue.flatMap({ try? JSONEncoder().encode($0) }) { defaults?.set(data, forKey: key) } else { defaults?.removeObject(forKey: key) }
        }
    }
}

extension DaySteps {
    /// Fails while the iPhone is locked.
    static func read(from store: HKHealthStore, parts: [Part], midnight: Date, now: Date) async throws -> DaySteps {
        var counted: [Date: Double] = [:]
        for part in parts {
            var sum = 0.0
            for time in part.times { sum += try await countSteps(in: store, from: time.start, to: time.end) }
            counted[part.start] = sum
        }
        return DaySteps(midnight: midnight, health: try await countSteps(in: store, from: midnight, to: now), counted: counted, read: now)
    }

    /// The same sum as in the Health app. The interval of a collection splits samples that reach beyond the time.
    static func countSteps(in store: HKHealthStore, from start: Date, to end: Date, only predicate: NSPredicate? = nil) async throws -> Double {
        let time = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let seconds = max(1, Int(end.timeIntervalSince(start).rounded(.up)))
        let query = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: predicate ?? time),
                                                          options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(second: seconds))
        do {
            let sum = try await query.result(for: store).statistics(for: start)?.sumQuantity()
            return sum?.doubleValue(for: .count()) ?? 0
        } catch let error as HKError where error.code == .errorNoData {
            return 0
        }
    }
}
