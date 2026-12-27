import Foundation
import Observation

/// Owns the real walk. It lives as long as the app and not as long as a screen, because the watch can also start,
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
    @ObservationIgnored private var watch: WatchLink?
    @ObservationIgnored private var timer: Timer?
    /// Why the last command from the watch was refused, for a few seconds.
    @ObservationIgnored private var refusal: (text: String, until: Date)?

    init(store: WalkStore, belt: BeltScanner, health: HealthExport) {
        self.store = store
        self.belt = belt
        self.health = health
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

    @discardableResult
    func open() -> BeltSession {
        if let session { return session }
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
        guard let session else { return }
        session.close()
        self.session = nil
        if let record = session.walk.record {
            store.add(record)
            finished = record
            Task { await health.finished(record, all: store.records) }
        }
        watch?.update()
    }

    private func tick() {
        if let session, session.isEnding, !(belt.isReady && belt.isMoving) { return finish() }
        watch?.update()
    }

    // MARK: Watch

    private func handle(_ command: WatchCommand) -> WalkSnapshot {
        refusal = nil
        if !command.isTimely() {
            refuse("Der Befehl kam zu spät an. Versuch es noch einmal.")
        } else {
            switch command.kind {
            case .refresh:
                // The belt was started with the remote while the iPhone was locked.
                if session == nil, !isTesting, belt.isReady, belt.isMoving { open() }
            case .start:
                if belt.isReady, belt.canStart {
                    open().start()
                } else if !belt.isMoving {
                    refuse("Das Band ist gerade nicht bereit.")
                }
            case .stop:
                if belt.phase != .connected {
                    refuse("Das iPhone ist nicht mit dem Band verbunden. Nimm die Fernbedienung.")
                } else if let session {
                    session.halt()
                } else {
                    belt.stopBelt()
                }
            case .speed:
                if let speed = command.speed { session?.setSpeed(speed) }
            case .end:
                if session == nil, belt.phase == .connected, belt.isMoving { belt.stopBelt() }
                end()
            }
        }
        return snapshot()
    }

    private func refuse(_ text: String) {
        refusal = (text, .now.addingTimeInterval(6))
    }

    func snapshot() -> WalkSnapshot {
        var snapshot = WalkSnapshot(state: state)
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
                                      kilometers: finished.kilometers, calories: finished.calories)
        }
        return snapshot
    }

    private var state: WalkSnapshot.State {
        if belt.isReady {
            guard belt.isMoving else { return (session?.walk.seconds ?? 0) > 0 ? .paused : .ready }
            if session?.isEnding == true { return .ending }
            return session?.isWalking == true ? .walking : .starting
        }
        if belt.bluetooth == .poweredOff || belt.bluetooth == .unauthorized { return .bluetoothOff }
        if [.waiting, .connecting, .reading, .connected].contains(belt.phase) { return .connecting }
        return belt.savedName == nil ? .noBelt : .disconnected
    }
}
