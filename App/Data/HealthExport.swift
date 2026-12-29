import HealthKit
import Observation
import UIKit

/// Writes real walks to Apple Health as indoor walking workouts. Demo walks never get here, see `HealthPlan`.
/// Steps are written so that Health shows the walk once and in full, whatever iPhone and watch have counted, see `HealthSteps`.
@MainActor
@Observable
final class HealthExport {
    enum State: Codable, Equatable {
        /// Not written yet: iPhone locked, no answer from Health or not allowed. Tried again when the app opens.
        case waiting
        case saved
        /// Written because the user wanted it, whatever other sources have.
        case kept
        /// Another source has a workout at the same time, so nothing was written.
        case covered(String)
        /// Written, and later another source came along with the same time.
        case doubled(String)
        /// Saving was off, or the entry was removed again.
        case skipped
    }

    private(set) var states: [UUID: State] { didSet { defaults.set(try? JSONEncoder().encode(states), forKey: "healthStates") } }
    private(set) var problem: String?
    private(set) var steps: [UUID: HealthSteps.Report] { didSet { defaults.set(try? JSONEncoder().encode(steps), forKey: "healthSteps") } }
    private(set) var stepsProblem: String?
    var addsSteps: Bool { didSet { defaults.set(addsSteps, forKey: "addsStepsToHealth") } }
    var isOn: Bool { didSet { defaults.set(isOn, forKey: "savesToHealth") } }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let store = HKHealthStore()
    private(set) var isWorking = false
    @ObservationIgnored private var worksAgain = false
    @ObservationIgnored private var records: [WalkRecord] = []

    /// Marks everything that belongs to a walk, so it can be found again.
    private static let walkKey = "PadBuddyWalk"
    private static let distance = HKQuantityType(.distanceWalkingRunning)
    private static let energy = HKQuantityType(.activeEnergyBurned)
    private static let stepCount = HKQuantityType(.stepCount)
    /// Everything PadBuddy writes.
    private static let written: [HKSampleType] = [.workoutType(), distance, energy, stepCount]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        states = defaults.data(forKey: "healthStates").flatMap { try? JSONDecoder().decode([UUID: State].self, from: $0) } ?? [:]
        steps = defaults.data(forKey: "healthSteps").flatMap { try? JSONDecoder().decode([UUID: HealthSteps.Report].self, from: $0) } ?? [:]
        addsSteps = defaults.object(forKey: "addsStepsToHealth") as? Bool ?? true
        isOn = defaults.object(forKey: "savesToHealth") as? Bool ?? true
    }

    var isDenied: Bool { HKHealthStore.isHealthDataAvailable() && store.authorizationStatus(for: .workoutType()) == .sharingDenied }

    /// Workouts may be written, but not everything that belongs to them.
    var isIncomplete: Bool { [Self.distance, Self.energy].contains { store.authorizationStatus(for: $0) != .sharingAuthorized } }

    /// A walk has just ended.
    func finished(_ record: WalkRecord, all records: [WalkRecord]) async {
        guard record.isReal else { return }
        states[record.id] = isOn ? .waiting : .skipped
        await update(records)
    }

    /// Writes the walk although another source has it or saving was off.
    func save(_ record: WalkRecord) async {
        guard record.isReal else { return }
        await exclusively {
            await self.write(record, evenIfCovered: true)
            if self.wantsSteps(record) { await self.addSteps(record) }
        }
    }

    /// Takes PadBuddy's workout out of Health again, because another source has one. The added steps stay.
    func remove(_ record: WalkRecord) async {
        await exclusively {
            do {
                try await self.delete(record.id)
                if case .doubled(let source) = self.states[record.id] { self.states[record.id] = .covered(source) } else { self.states[record.id] = .skipped }
                self.problem = nil
            } catch {
                self.problem = "Der Eintrag ließ sich nicht entfernen. Du kannst ihn in der Health-App löschen."
            }
        }
    }

    /// What PadBuddy knows without asking Health. Another source's workout does not count, but added steps do.
    static func hasWritten(_ state: State?, steps: HealthSteps.Report?) -> Bool {
        switch state {
        case .saved, .kept, .doubled: true
        default: (steps?.added ?? 0) > 0
        }
    }

    /// Asks Health, because the user may have deleted the entry there. Without permission only the own notes are left.
    func hasEntries(_ record: WalkRecord) async -> Bool {
        guard record.isReal, HKHealthStore.isHealthDataAvailable() else { return false }
        let isKnown = Self.hasWritten(states[record.id], steps: steps[record.id])
        do {
            var isSure = true
            for type in Self.written {
                switch store.authorizationStatus(for: type) {
                case .sharingAuthorized: if try await hasSamples(of: type, record.id) { return true }
                case .sharingDenied:
                    if (try? await hasSamples(of: type, record.id)) == true { return true }
                    isSure = false
                default: break
                }
            }
            return isSure ? false : isKnown
        } catch {
            return isKnown
        }
    }

    /// The walk is about to be deleted. Takes everything PadBuddy wrote for it out of Health, or leaves it there with `keepsEntries`,
    /// and forgets the walk. False if something could not be removed, then the walk has to stay.
    func erase(_ record: WalkRecord, keepsEntries: Bool) async -> Bool {
        // Otherwise a write that is still going on would leave an entry behind.
        while isWorking { try? await Task.sleep(for: .milliseconds(100)) }
        var isDone = false
        await exclusively {
            if record.isReal, !keepsEntries, HKHealthStore.isHealthDataAvailable() {
                do {
                    guard try await self.canErase(record) else { return }
                    try await self.delete(record.id, types: Self.written)
                } catch {
                    return
                }
            }
            self.states[record.id] = nil
            self.steps[record.id] = nil
            isDone = true
        }
        return isDone
    }

    /// `delete` skips what PadBuddy may no longer write, so entries would stay without anyone noticing.
    private func canErase(_ record: WalkRecord) async throws -> Bool {
        let denied = Self.written.filter { store.authorizationStatus(for: $0) == .sharingDenied }
        if denied.contains(.workoutType()), Self.hasWritten(states[record.id], steps: nil) { return false }
        if denied.contains(Self.stepCount), (steps[record.id]?.added ?? 0) > 0 { return false }
        for type in denied {
            // Without any permission Health may refuse the question as well.
            if (try? await hasSamples(of: type, record.id)) == true { return false }
        }
        return true
    }

    /// Catches up on what is still waiting. A workout of the watch can arrive late, so recent walks are checked again.
    func update(_ records: [WalkRecord]) async {
        self.records = records
        guard !isWorking else {
            worksAgain = true
            return
        }
        await exclusively { await self.catchUp() }
    }

    private func catchUp() async {
        for record in records {
            switch states[record.id] {
            case .waiting:
                if isOn { await write(record, evenIfCovered: false) }
            case .saved where Date.now.timeIntervalSince(record.end) < 86_400:
                if let plan = HealthPlan(record), let other = try? await otherSource(for: plan) { states[record.id] = .doubled(other) }
            default: break
            }
            // Steps of the watch can arrive late as well.
            if Date.now.timeIntervalSince(record.end) < 86_400, wantsSteps(record) { await addSteps(record) }
        }
    }

    /// Two writers at once could save a walk twice.
    private func exclusively(_ work: () async -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        await work()
        while worksAgain {
            worksAgain = false
            await catchUp()
        }
        isWorking = false
    }

    private func write(_ record: WalkRecord, evenIfCovered: Bool) async {
        guard let plan = HealthPlan(record), HKHealthStore.isHealthDataAvailable() else { return }
        // Health is closed while the iPhone is locked. finishWorkout then may save nothing without an error.
        // In the background nobody could answer the question for permission.
        guard UIApplication.shared.isProtectedDataAvailable, UIApplication.shared.applicationState != .background else {
            states[record.id] = .waiting
            return
        }
        do {
            try await requestAuthorization()
            guard store.authorizationStatus(for: .workoutType()) == .sharingAuthorized else {
                states[record.id] = .waiting
                problem = nil
                return
            }
            let written = evenIfCovered ? State.kept : .saved
            if try await hasWorkout(record.id) {
                states[record.id] = written
            } else if !evenIfCovered, let other = try await otherSource(for: plan) {
                states[record.id] = .covered(other)
            } else {
                // Samples of a failed attempt would count twice.
                try await delete(record.id)
                try await build(plan, id: record.id)
                states[record.id] = written
            }
            problem = nil
        } catch {
            states[record.id] = .waiting
            problem = error.localizedDescription
            if (try? await hasWorkout(record.id)) == true {
                states[record.id] = .saved
                problem = nil
            } else {
                try? await delete(record.id)
            }
        }
    }

    private func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [.workoutType(), Self.distance, Self.energy, Self.stepCount], read: [.workoutType(), Self.stepCount])
    }

    // MARK: Steps

    /// Steps count for walks that are in Health, also if another source wrote the workout.
    private func wantsSteps(_ record: WalkRecord) -> Bool {
        guard addsSteps, steps[record.id]?.isRemoved != true else { return false }
        switch states[record.id] {
        case .saved, .kept, .covered, .doubled: return true
        default: return false
        }
    }

    /// The user asks for it, so an earlier removal no longer counts.
    func compareSteps(_ record: WalkRecord) async {
        await exclusively { await self.addSteps(record, again: true) }
    }

    func removeSteps(_ record: WalkRecord) async {
        await exclusively {
            do {
                try await self.delete(record.id, types: [Self.stepCount])
                self.steps[record.id]?.added = 0
                self.steps[record.id]?.isRemoved = true
                self.stepsProblem = nil
                if let plan = HealthPlan(record) { self.steps[record.id]?.total = try await self.countSteps(plan) }
            } catch {
                self.stepsProblem = error.localizedDescription
            }
        }
    }

    /// With `again` both ways are tried anew, because the order of the sources in Health may have changed.
    private func addSteps(_ record: WalkRecord, again: Bool = false) async {
        guard let plan = HealthPlan(record), HKHealthStore.isHealthDataAvailable(),
              UIApplication.shared.isProtectedDataAvailable, UIApplication.shared.applicationState != .background else { return }
        do {
            try await requestAuthorization()
            guard store.authorizationStatus(for: Self.stepCount) == .sharingAuthorized, try await Self.canReadSteps(in: store) else {
                stepsProblem = "PadBuddy braucht für Schritte die Erlaubnis zum Lesen und zum Schreiben. Öffne die Health-App, tippe auf Dein Profil, dann auf „Apps“ und „PadBuddy“."
                return
            }
            let calculated = Int(record.steps.rounded())
            let counted = try await countSteps(plan, onlyOthers: true)
            let others = try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: Self.stepCount, predicate: Self.others(in: plan))], sortDescriptors: [])
                .result(for: store).map { DateInterval(start: $0.startDate, end: $0.endDate) }
            let old = steps[record.id]
            let isKnown = old.map { !$0.isRemoved && $0.calculated == calculated && $0.counted == counted && ($0.isSettled == true || !$0.isShort) } ?? false
            if let old, isKnown, !again {
                var report = old
                report.total = try await countSteps(plan)
                if report != old { steps[record.id] = report }
            } else {
                // Without a report nobody would know about steps that were written before a failure.
                steps[record.id] = nil
                func write(_ new: HealthSteps) async throws -> HealthSteps.Report {
                    try await replaceSteps(of: record.id, with: new)
                    return HealthSteps.Report(calculated: calculated, counted: counted, added: new.added, total: try await countSteps(plan), isSettled: true)
                }
                let gaps = HealthSteps.gaps(plan: plan, calculated: calculated, counted: counted, others: others)
                var report = try await write(gaps)
                if report.isShort || report.isOver {
                    let whole = try await write(.whole(plan: plan, calculated: calculated, counted: counted))
                    report = whole.isBetter(than: report) ? whole : try await write(gaps)
                }
                steps[record.id] = report
            }
            stepsProblem = nil
        } catch {
            stepsProblem = error.localizedDescription
        }
    }

    private func replaceSteps(of id: UUID, with new: HealthSteps) async throws {
        try await delete(id, types: [Self.stepCount])
        let samples = new.samples.map {
            HKQuantitySample(type: Self.stepCount, quantity: HKQuantity(unit: .count(), doubleValue: Double($0.steps)), start: $0.start, end: $0.end,
                             metadata: [Self.walkKey: id.uuidString])
        }
        if !samples.isEmpty { try await store.save(samples) }
    }

    /// Health does not tell if reading is allowed, it just finds nothing. An iPhone always counts some steps within a week,
    /// so without any PadBuddy must not take them for zero and add everything a second time.
    static func canReadSteps(in store: HKHealthStore) async throws -> Bool {
        let week = HKQuery.predicateForSamples(withStart: Date.now.addingTimeInterval(-7 * 86_400), end: nil, options: [])
        let found = HKSampleQueryDescriptor(predicates: [.quantitySample(type: stepCount, predicate: withoutOwn(week))], sortDescriptors: [], limit: 1)
        return try await !found.result(for: store).isEmpty
    }

    private func countSteps(_ plan: HealthPlan, onlyOthers: Bool = false) async throws -> Int {
        Int(try await DaySteps.countSteps(in: store, from: plan.start, to: plan.end, only: onlyOthers ? Self.others(in: plan) : nil).rounded())
    }

    private static func others(in plan: HealthPlan) -> NSPredicate {
        withoutOwn(HKQuery.predicateForSamples(withStart: plan.start, end: plan.end, options: []))
    }

    private static func withoutOwn(_ predicate: NSPredicate) -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: [predicate, NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: HKSource.default()))])
    }

    private func build(_ plan: HealthPlan, id: UUID) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .walking
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: nil)
        let metadata: [String: Any] = [Self.walkKey: id.uuidString]
        try await Self.done { builder.beginCollection(withStart: plan.start, completion: $0) }
        let samples = plan.samples.flatMap { sample -> [HKSample] in
            [(Self.distance, HKQuantity(unit: .meter(), doubleValue: sample.meters)),
             (Self.energy, HKQuantity(unit: .kilocalorie(), doubleValue: sample.calories))]
                .filter { store.authorizationStatus(for: $0.0) == .sharingAuthorized }
                .map { HKQuantitySample(type: $0.0, quantity: $0.1, start: sample.start, end: sample.end, metadata: metadata) }
        }
        if !samples.isEmpty { try await Self.done { builder.add(samples, completion: $0) } }
        let events = plan.pauses.flatMap {
            [HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: $0.start, duration: 0), metadata: nil),
             HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: $0.end, duration: 0), metadata: nil)]
        }
        if !events.isEmpty { try await Self.done { builder.addWorkoutEvents(events, completion: $0) } }
        try await Self.done { builder.addMetadata(metadata.merging([HKMetadataKeyIndoorWorkout: true]) { $1 }, completion: $0) }
        try await Self.done { builder.endCollection(withEnd: plan.end, completion: $0) }
        let isSaved = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            builder.finishWorkout { workout, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: workout != nil) }
            }
        }
        if !isSaved { throw Failure() }
    }

    private struct Failure: LocalizedError {
        var errorDescription: String? { "Apple Health hat das Training nicht angenommen." }
    }

    private static func done(_ call: (@escaping @Sendable (Bool, Error?) -> Void) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            call { isDone, error in
                if isDone { continuation.resume() } else { continuation.resume(throwing: error ?? Failure()) }
            }
        }
    }

    // MARK: Looking into Health

    private static func predicate(_ id: UUID) -> NSPredicate {
        HKQuery.predicateForObjects(withMetadataKey: walkKey, allowedValues: [id.uuidString])
    }

    /// An app always sees its own entries, whatever it may read otherwise.
    private func hasWorkout(_ id: UUID) async throws -> Bool {
        try await !workouts(Self.predicate(id)).isEmpty
    }

    private func hasSamples(of type: HKSampleType, _ id: UUID) async throws -> Bool {
        try await !HKSampleQueryDescriptor(predicates: [.sample(type: type, predicate: Self.predicate(id))], sortDescriptors: [], limit: 1).result(for: store).isEmpty
    }

    /// The name of another source with a workout at the same time. Finds nothing if reading is not allowed.
    private func otherSource(for plan: HealthPlan) async throws -> String? {
        try await workouts(HKQuery.predicateForSamples(withStart: plan.start, end: plan.end, options: []))
            .first { $0.sourceRevision.source != .default() && plan.isCovered(from: $0.startDate, to: $0.endDate) }?
            .sourceRevision.source.name
    }

    private func workouts(_ predicate: NSPredicate) async throws -> [HKWorkout] {
        try await HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: []).result(for: store)
    }

    /// Without other types: the workout and what belongs to it. Steps live on their own.
    private func delete(_ id: UUID, types: [HKSampleType]? = nil) async throws {
        for type in types ?? [.workoutType(), Self.distance, Self.energy] where store.authorizationStatus(for: type) == .sharingAuthorized {
            do {
                _ = try await store.deleteObjects(of: type, predicate: Self.predicate(id))
            } catch let error as HKError where error.code == .errorNoData {
                // Nothing there to delete.
            }
        }
    }
}
