import HealthKit
import Observation
import UIKit

/// Writes real walks to Apple Health as indoor walking workouts. Demo walks never get here, see `HealthPlan`.
/// Steps are left out on purpose: iPhone and watch count their own, and both together would be too many.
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
    var isOn: Bool { didSet { defaults.set(isOn, forKey: "savesToHealth") } }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var isWorking = false
    @ObservationIgnored private var worksAgain = false
    @ObservationIgnored private var records: [WalkRecord] = []

    /// Marks everything that belongs to a walk, so it can be found again.
    private static let walkKey = "PadBuddyWalk"
    private static let distance = HKQuantityType(.distanceWalkingRunning)
    private static let energy = HKQuantityType(.activeEnergyBurned)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        states = defaults.data(forKey: "healthStates").flatMap { try? JSONDecoder().decode([UUID: State].self, from: $0) } ?? [:]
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
        await exclusively { await self.write(record, evenIfCovered: true) }
    }

    /// Takes PadBuddy's entry out of Health again.
    func remove(_ record: WalkRecord) async {
        await exclusively {
            do {
                try await self.delete(record.id)
                self.states[record.id] = .skipped
                self.problem = nil
            } catch {
                self.problem = "Der Eintrag ließ sich nicht entfernen. Du kannst ihn in der Health-App löschen."
            }
        }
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
            try await store.requestAuthorization(toShare: [.workoutType(), Self.distance, Self.energy], read: [.workoutType()])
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

    /// The name of another source with a workout at the same time. Finds nothing if reading is not allowed.
    private func otherSource(for plan: HealthPlan) async throws -> String? {
        try await workouts(HKQuery.predicateForSamples(withStart: plan.start, end: plan.end, options: []))
            .first { $0.sourceRevision.source != .default() && plan.isCovered(from: $0.startDate, to: $0.endDate) }?
            .sourceRevision.source.name
    }

    private func workouts(_ predicate: NSPredicate) async throws -> [HKWorkout] {
        try await HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: []).result(for: store)
    }

    private func delete(_ id: UUID) async throws {
        for type in [.workoutType(), Self.distance, Self.energy] as [HKSampleType] where store.authorizationStatus(for: type) == .sharingAuthorized {
            do {
                _ = try await store.deleteObjects(of: type, predicate: Self.predicate(id))
            } catch let error as HKError where error.code == .errorNoData {
                // Nothing there to delete.
            }
        }
    }
}
