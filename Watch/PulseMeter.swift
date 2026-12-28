import HealthKit
import Observation

/// The current pulse during a real walk. Only a workout session makes the watch measure every few seconds.
/// It has no workout builder on purpose: without one no workout is saved, that is up to the iPhone.
@MainActor
@Observable
final class PulseMeter: NSObject {
    /// Beats per minute, nil without a fresh value.
    private(set) var beats: Double?

    @ObservationIgnored private var measured = Date.distantPast
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var query: HKAnchoredObjectQuery?
    @ObservationIgnored private var started: Date?
    @ObservationIgnored private var rule = PulseRule()
    /// Not allowed, or another app has taken over with its own workout. Not tried again during this walk.
    @ObservationIgnored private var isBlocked = false

    private static let heartRate = HKQuantityType(.heartRate)

    /// Also true while the question for permission is open.
    var isRunning: Bool { started != nil }

    /// Called about every second while the app runs.
    func update(_ phone: PhoneLink, now: Date = .now) {
        if beats != nil, now.timeIntervalSince(measured) > PulseRule.freshness { beats = nil }
        switch rule.action(for: phone.snapshot, answered: phone.lastAnswer, started: started, now: now) {
        case .run:
            if let session {
                if session.state == .paused { session.resume() }
            } else if phone.isLive {
                start()
            }
        case .pause:
            if let session, session.state == .running { session.pause() }
        case .end:
            end()
            isBlocked = false
        }
    }

    /// Also called when the iPhone has opened the app for a walk, before its state has arrived.
    func start() {
        guard started == nil, !isBlocked, HKHealthStore.isHealthDataAvailable() else { return }
        let start = Date.now
        started = start
        Task {
            do {
                try await store.requestAuthorization(toShare: [.workoutType()], read: [Self.heartRate])
                // The walk may be over by the time the question is answered.
                guard started == start, session == nil else { return }
                guard store.authorizationStatus(for: .workoutType()) == .sharingAuthorized else { return block() }
                let configuration = HKWorkoutConfiguration()
                configuration.activityType = .walking
                configuration.locationType = .indoor
                let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
                adopt(session, since: .now)
                session.startActivity(with: .now)
            } catch {
                if started == start { block() }
            }
        }
    }

    /// The app has crashed during a walk and was opened again by the system. If the walk is over, the next update ends the session.
    func recover() {
        store.recoverActiveWorkoutSession { @Sendable [weak self] session, _ in
            guard let session else { return }
            Task { @MainActor in
                guard let self, self.session == nil else { return session.end() }
                self.started = .now
                self.adopt(session, since: .now)
            }
        }
    }

    private func adopt(_ session: HKWorkoutSession, since start: Date) {
        session.delegate = self
        self.session = session
        // HealthKit answers on its own queue.
        let answer: @Sendable (HKAnchoredObjectQuery, [HKSample]?, [HKDeletedObject]?, HKQueryAnchor?, Error?) -> Void = { [weak self] _, samples, _, _, _ in
            self?.received(samples)
        }
        let query = HKAnchoredObjectQuery(type: Self.heartRate, predicate: HKQuery.predicateForSamples(withStart: start, end: nil, options: .strictStartDate),
                                          anchor: nil, limit: HKObjectQueryNoLimit, resultsHandler: answer)
        query.updateHandler = answer
        store.execute(query)
        self.query = query
    }

    nonisolated private func received(_ samples: [HKSample]?) {
        guard let last = samples?.compactMap({ $0 as? HKQuantitySample }).max(by: { $0.endDate < $1.endDate }) else { return }
        let beats = last.quantity.doubleValue(for: .count().unitDivided(by: .minute()))
        let date = last.endDate
        Task { @MainActor in
            guard self.session != nil, date > self.measured else { return }
            self.measured = date
            self.beats = beats
        }
    }

    private func end() {
        guard started != nil else { return }
        started = nil
        beats = nil
        if let query { store.stop(query) }
        query = nil
        let old = session
        session = nil
        old?.end()
    }

    private func block() {
        isBlocked = true
        end()
    }

    /// Not by us: another app has started its own workout. That one goes first.
    private func ended(_ id: ObjectIdentifier) {
        guard let session, ObjectIdentifier(session) == id else { return }
        block()
    }
}

extension PulseMeter: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended || toState == .stopped else { return }
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in self.ended(id) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in self.ended(id) }
    }
}
