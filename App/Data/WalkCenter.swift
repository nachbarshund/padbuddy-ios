import Foundation
import Observation
import UIKit

/// Owns the running walk, real or as a demo. It lives as long as the app and not as long as a screen, because the watch can also start,
/// stop and end a walk while the iPhone is locked.
@MainActor
@Observable
final class WalkCenter {
    private(set) var session: BeltSession?
    /// The last walk that was saved since the app started.
    private(set) var finished: WalkRecord?
    /// The test screen shows the treadmill, a running belt does not open the walk then.
    @ObservationIgnored var isTesting = false

    @ObservationIgnored private let store: WalkStore
    @ObservationIgnored private let belt: BeltScanner
    @ObservationIgnored private let health: HealthExport
    @ObservationIgnored private let daySteps: DayStepsReader
    @ObservationIgnored private var watch: WatchLink?
    @ObservationIgnored private var timer: Timer?
    /// Why the last command from the watch was refused, for a few seconds.
    @ObservationIgnored private var refusal: (text: String, until: Date)?
    /// The real belt was running a moment ago.
    @ObservationIgnored private var wasMoving = false
    @ObservationIgnored private var backgroundTime = UIBackgroundTaskIdentifier.invalid

    init(store: WalkStore, belt: BeltScanner, health: HealthExport, daySteps: DayStepsReader) {
        self.store = store
        self.belt = belt
        self.health = health
        self.daySteps = daySteps
        // Before the watch can start a new walk.
        LiveWalk.endLeftovers()
        guard !belt.isExample else { return }
        watch = WatchLink(current: { [unowned self] in snapshot() }, handle: { [unowned self] in handle($0) })
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private var isDemo: Bool { session?.isDemo == true }

    /// The walk on the real treadmill. A demo makes room for it.
    @discardableResult
    func open() -> BeltSession {
        if let session, !session.isDemo { return session }
        if let demo = close() { store.add(demo) }
        return open(belt)
    }

    /// The same walk on a simulated treadmill. The real one is not involved.
    @discardableResult
    func openDemo() -> BeltSession {
        if let session { return session }
        let demo = DemoBelt(pace: store.usesTimeLapse ? DemoBelt.timeLapse : 1)
        let session = open(demo)
        demo.connect()
        return session
    }

    private func open(_ belt: any WalkBelt) -> BeltSession {
        let session = BeltSession(belt: belt, body: store.body)
        session.onChange = { [weak self] in self?.tick() }
        self.session = session
        return session
    }

    /// Stops the belt if it runs. The walk is saved as soon as it stands.
    func end() {
        guard let session else { return }
        if session.end() { finish() }
    }

    private func finish() {
        if let record = close() {
            store.add(record)
            finished = record
            daySteps.passOn(store.records, live: [], isUrgent: true)
            if record.isReal { Task { await health.finished(record, all: store.records) } }
        }
        watch?.update()
    }

    /// False if the entries in Apple Health could not be removed, then the walk stays.
    func delete(_ record: WalkRecord, keepsHealth: Bool) async -> Bool {
        guard await health.erase(record, keepsEntries: keepsHealth) else { return false }
        store.delete(record.id)
        // The watch still shows the last walk.
        if finished?.id == record.id { finished = nil }
        watch?.update()
        if record.isReal {
            Task {
                await daySteps.update(store.records, live: session?.realSegments ?? [])
                daySteps.passOn(store.records, live: session?.realSegments ?? [], isUrgent: true)
            }
        }
        return true
    }

    /// Returns what there is to save.
    private func close() -> WalkRecord? {
        guard let session else { return nil }
        let record = session.record
        session.close()
        self.session = nil
        endBackgroundTime()
        return record
    }

    /// No Bluetooth message wakes the app for a demo. iOS grants about half a minute, enough to look at the
    /// Lock Screen and the Dynamic Island. After that the demo stands still until the app is opened again.
    func enteredBackground() {
        guard isDemo, backgroundTime == .invalid else { return }
        backgroundTime = UIApplication.shared.beginBackgroundTask(withName: "Demo") { [weak self] in
            MainActor.assumeIsolated { self?.endBackgroundTime() }
        }
    }

    func endBackgroundTime() {
        guard backgroundTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTime)
        backgroundTime = .invalid
    }

    private func tick() {
        // A real belt that runs always gets the screen with its stop button.
        if isDemo, !isTesting, belt.isReady, belt.isMoving { open() }
        if let session, session.isEnding, !(session.belt.isReady && session.belt.isMoving) { return finish() }
        let isMoving = session?.isDemo == false && belt.isReady && belt.isMoving
        if isMoving, !wasMoving, store.measuresPulse { watch?.openWatchApp() }
        wasMoving = isMoving
        // The widget also counts on while the iPhone is locked.
        if isMoving, let session { daySteps.passOn(store.records, live: session.realSegments) }
        watch?.update()
    }

    // MARK: Watch

    private func handle(_ command: WatchCommand) -> WalkSnapshot {
        refusal = nil
        if !command.isTimely() {
            refuse("Der Befehl kam zu spät an. Versuch es noch einmal.")
        } else if !command.isMeant(forDemo: isDemo) {
            refuse("Das Training auf dem iPhone hat gewechselt. Versuch es noch einmal.")
        } else {
            switch command.kind {
            case .refresh:
                // The belt was started with the remote while the iPhone was locked.
                if session == nil || isDemo, !isTesting, belt.isReady, belt.isMoving { open() }
            case .start:
                if isDemo {
                    session?.start()
                } else if belt.isReady, belt.canStart {
                    open().start()
                } else if !belt.isMoving {
                    refuse("Das Band ist gerade nicht bereit.")
                }
            case .stop:
                if isDemo {
                    session?.halt()
                    if belt.phase == .connected, belt.isMoving { belt.stopBelt() }
                } else if belt.phase != .connected {
                    refuse("Das iPhone ist nicht mit dem Band verbunden. Nimm die Fernbedienung.")
                } else if let session {
                    session.halt()
                } else {
                    belt.stopBelt()
                }
            case .speed:
                if let speed = command.speed { session?.setSpeed(speed) }
            case .end:
                if session == nil || isDemo, belt.phase == .connected, belt.isMoving { belt.stopBelt() }
                end()
            }
        }
        return snapshot()
    }

    private func refuse(_ text: String) {
        refusal = (text, .now.addingTimeInterval(6))
    }

    func snapshot() -> WalkSnapshot {
        let belt = session?.belt ?? self.belt
        var snapshot = WalkSnapshot(state: state)
        snapshot.isDemo = isDemo
        snapshot.measuresPulse = store.measuresPulse
        snapshot.beltName = belt.savedName
        snapshot.canStart = belt.isReady && belt.canStart
        snapshot.slowest = belt.speedRange?.lowerBound
        snapshot.fastest = belt.speedRange?.upperBound
        if belt.isReady { snapshot.speed = session?.speed ?? belt.speed }
        if let walk = session?.walk {
            snapshot.seconds = walk.seconds
            snapshot.steps = walk.steps
            snapshot.kilometers = walk.kilometers
            snapshot.calories = walk.calories
        }
        if let refusal, refusal.until > .now { snapshot.message = refusal.text } else { snapshot.message = belt.message }
        if session == nil, let finished {
            snapshot.finished = .init(id: finished.id, end: finished.end, seconds: finished.seconds, steps: finished.steps,
                                      kilometers: finished.kilometers, calories: finished.calories, isDemo: !finished.isReal)
        }
        return snapshot
    }

    private var state: WalkSnapshot.State {
        let current = session?.belt ?? belt
        if current.isReady {
            guard current.isMoving else { return (session?.walk.seconds ?? 0) > 0 ? .paused : .ready }
            if session?.isEnding == true { return .ending }
            return session?.isWalking == true ? .walking : .starting
        }
        if belt.bluetooth == .poweredOff || belt.bluetooth == .unauthorized { return .bluetoothOff }
        if [.waiting, .connecting, .reading, .connected].contains(belt.phase) { return .connecting }
        return belt.savedName == nil ? .noBelt : .disconnected
    }
}
