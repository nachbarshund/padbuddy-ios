import HealthKit
import Observation
import WidgetKit

/// Reads today's steps from Apple Health and passes them on to the widget. It never asks for permission, `HealthExport` does that
/// after the first walk.
@MainActor
@Observable
final class DayStepsReader {
    /// Kept from the last time, because the watch can wake the app while Health is closed.
    private var known: DaySteps? = StepsBoard.note?.day
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var pacer = StepsPacer()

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
                if StepsBoard.note != nil {
                    StepsBoard.note = nil
                    WidgetCenter.shared.reloadTimelines(ofKind: StepsBoard.widgetKind)
                }
                return
            }
            let day = try await DaySteps.read(from: store, parts: DaySteps.parts(of: records, live: live, since: midnight), midnight: midnight, now: now)
            // PadBuddy may have begun to write in the meantime.
            guard !Task.isCancelled else { return }
            known = day
            passOn(records, live: live)
        } catch {}
    }

    /// Demo steps never get here, `live` is empty then.
    func passOn(_ records: [WalkRecord], live: [WalkSegment], isUrgent: Bool = false, now: Date = .now) {
        guard let total = total(records, live: live), pacer.isDue(total, now: now, isUrgent: isUrgent),
              let day = StepsNote.newer(known, StepsBoard.note?.day), Calendar.current.isDate(day.midnight, inSameDayAs: now) else { return }
        known = day
        StepsBoard.note = StepsNote(day: day, parts: DaySteps.parts(of: records, live: live, since: day.midnight), date: now)
        WidgetCenter.shared.reloadTimelines(ofKind: StepsBoard.widgetKind)
    }
}
