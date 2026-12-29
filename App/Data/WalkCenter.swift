import Foundation
import Observation
import UIKit

/// Owns the running walk: on the connected treadmill, without a connection or as a demo. It lives as long as the app and not
/// as long as a screen, because the watch can also start, stop and end a walk while the iPhone is locked.
@MainActor
@Observable
final class WalkCenter {
    private(set) var session: BeltSession?
    /// The last walk that was saved since the app started.
    private(set) var finished: WalkRecord?
    /// The last walk that has ended, for the screen that follows. Not saved if it was too short.
    private(set) var ended: WalkRecord?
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
    /// A real walk was running a moment ago.
    @ObservationIgnored private var wasMoving = false
    @ObservationIgnored private var backgroundTime = UIBackgroundTaskIdentifier.invalid

    init(store: WalkStore, belt: BeltScanner, health: HealthExport, daySteps: DayStepsReader) {
        self.store = store
        self.belt = belt
        self.health = health
        self.daySteps = daySteps
        // Before the watch can start a new walk.
        let manualWalk = StartScreen.name == nil ? store.manualWalk : nil
        LiveWalk.endLeftovers(keepsManual: manualWalk != nil)
        guard !belt.isExample else { return }
        if let manualWalk { open(ManualBelt(manualWalk.belt), walk: manualWalk.walk).manualBelt?.connect() }
        watch = WatchLink(current: { [unowned self] in snapshot() }, handle: { [unowned self] in handle($0) })
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private var isDemo: Bool { session?.isDemo == true }
    /// Nothing is open, or something that makes room for the running treadmill.
    private var canOpen: Bool { session?.givesWay != false }
    /// The watch has a walk without a connection, or can start one because the iPhone knows no treadmill.
    private var isManual: Bool {
        session?.isManual ?? (belt.savedName == nil && !isTesting && ![.connecting, .reading, .connected].contains(belt.phase))
    }

    /// The walk on the real treadmill. A demo or a walk without a connection makes room for it.
    @discardableResult
    func open() -> BeltSession {
        if let session, !session.givesWay { return session }
        if let record = close() { add(record) }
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

    /// A real walk on any treadmill. The user operates it and sets the same speed here.
    @discardableResult
    func openManual() -> BeltSession {
        if let session { return session }
        let manual = ManualBelt(speed: store.manualSpeed)
        let session = open(manual)
        manual.connect()
        return session
    }

    private func open(_ belt: any WalkBelt, walk: BeltWalk? = nil) -> BeltSession {
        let session = BeltSession(belt: belt, body: store.body, open: walk)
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
        let summary = session?.summary
        let record = close()
        // The demo counts its times back from now, so the saved one is the right one.
        ended = record ?? summary
        if let record {
            add(record)
            finished = record
            daySteps.passOn(store.records, live: [], isUrgent: true)
        }
        watch?.update()
    }

    private func add(_ record: WalkRecord) {
        store.add(record)
        if record.isReal { Task { await health.finished(record, all: store.records) } }
    }

    /// False if the entries in Apple Health could not be removed, then the walk stays.
    func delete(_ record: WalkRecord, keepsHealth: Bool) async -> Bool {
        guard await health.erase(record, keepsEntries: keepsHealth) else { return false }
        store.delete(record.id)
        // The watch still shows the last walk.
        if finished?.id == record.id { finished = nil }
        if ended?.id == record.id { ended = nil }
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
        if session.isManual { store.manualWalk = nil }
        self.session = nil
        endBackgroundTime()
        return record
    }

    /// No Bluetooth message wakes the app for a demo. iOS grants about half a minute, enough to look at the
    /// Lock Screen and the Dynamic Island. After that the demo stands still until the app is opened again.
    func enteredBackground() {
        keepManualWalk()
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

    /// Without a treadmill that reports, only this survives if iOS closes the app.
    private func keepManualWalk() {
        guard let session, let belt = session.manualBelt else { return }
        if store.manualSpeed != belt.speed { store.manualSpeed = belt.speed }
        guard belt.isMoving || belt.gap != nil || session.walk.seconds > 0 else { return }
        let old = store.manualWalk
        let new = ManualWalk(belt: belt.state, walk: session.walk)
        // While nothing changes, the rest follows from the clock.
        if let old, old.belt.speed == new.belt.speed, old.belt.begin == new.belt.begin, new.belt.clock.timeIntervalSince(old.belt.clock) < 30,
           UIApplication.shared.applicationState != .background { return }
        if old != new { store.manualWalk = new }
    }

    private func tick() {
        keepManualWalk()
        // A real belt that runs always gets the screen with its stop button.
        if session?.givesWay == true, !isTesting, belt.isReady, belt.isMoving { open() }
        if let session, session.isEnding, !(session.belt.isReady && session.belt.isMoving) { return finish() }
        let isMoving = session.map { !$0.isDemo && $0.belt.isReady && $0.belt.isMoving } ?? false
        if isMoving, !wasMoving, store.measuresPulse { watch?.openWatchApp() }
        wasMoving = isMoving
        // The widget also counts on while the iPhone is locked.
        if isMoving, let session { daySteps.passOn(store.records, live: session.realSegments) }
        watch?.update()
    }

    // MARK: Watch

    private func handle(_ command: WatchCommand) -> WalkSnapshot {
        refusal = nil
        // The app may have slept until now.
        session?.manualBelt?.tick()
        defer { keepManualWalk() }
        if !command.isTimely() {
            refuse("Der Befehl kam zu spät an. Versuch es noch einmal.")
        } else if !command.isMeant(forDemo: isDemo, manual: isManual) {
            refuse("Das Training auf dem iPhone hat gewechselt. Versuch es noch einmal.")
        } else {
            switch command.kind {
            case .refresh:
                // The belt was started with the remote while the iPhone was locked.
                if canOpen, !isTesting, belt.isReady, belt.isMoving { open() }
            case .start:
                if isDemo {
                    session?.start()
                } else if isManual {
                    openManual().start()
                } else if belt.isReady, belt.canStart {
                    open().start()
                } else if !belt.isMoving {
                    refuse("Das Band ist gerade nicht bereit.")
                }
            case .stop:
                if session?.givesWay == true {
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
                if canOpen, belt.phase == .connected, belt.isMoving { belt.stopBelt() }
                end()
            }
        }
        return snapshot()
    }

    private func refuse(_ text: String) {
        refusal = (text, .now.addingTimeInterval(6))
    }

    func snapshot() -> WalkSnapshot {
        // Without an open walk this stands for the next one.
        let next: any WalkBelt = isManual ? ManualBelt(speed: store.manualSpeed) : self.belt
        let belt = session?.belt ?? next
        var snapshot = WalkSnapshot(state: state(of: belt))
        snapshot.isDemo = isDemo
        snapshot.isManual = isManual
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

    private func state(of current: any WalkBelt) -> WalkSnapshot.State {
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
