import HealthKit
import Observation

/// Reads today's steps from Apple Health. It never asks for permission, `HealthExport` does that after the first walk.
@MainActor
@Observable
final class DayStepsReader {
    private var known: DaySteps?
    @ObservationIgnored private let store = HKHealthStore()

    /// Nil if Health is not allowed or was not read today, a sum without it would be wrong.
    func total(_ records: [WalkRecord], live: [WalkSegment] = []) -> Double? {
        guard let known, Calendar.current.isDateInToday(known.midnight) else { return nil }
        return known.total(records, live: live)
    }

    /// Health is closed while the iPhone is locked, then the last values stay.
    func update(_ records: [WalkRecord], live: [WalkSegment]) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let now = Date.now
        let midnight = Calendar.current.startOfDay(for: now)
        do {
            guard try await HealthExport.canReadSteps(in: store) else {
                known = nil
                return
            }
            var counted: [Date: Double] = [:]
            for part in DaySteps.parts(of: records, live: live, since: midnight) {
                var sum = 0.0
                for time in part.times { sum += try await HealthExport.countSteps(in: store, from: time.start, to: time.end) }
                counted[part.start] = sum
            }
            let health = try await HealthExport.countSteps(in: store, from: midnight, to: now)
            // PadBuddy may have begun to write in the meantime.
            guard !Task.isCancelled else { return }
            known = DaySteps(midnight: midnight, health: health, counted: counted)
        } catch {}
    }
}
