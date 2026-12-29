import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// The watch side of the connection to the iPhone.
@MainActor
@Observable
final class PhoneLink: NSObject {
    private(set) var snapshot: WalkSnapshot?
    /// The iPhone has answered within the last seconds.
    private(set) var isLive = false
    /// A command that did not get through.
    private(set) var problem: String?
    /// Waits for the answer to a start, a stop or the end.
    private(set) var waitingFor: WatchCommand.Kind?
    /// Shown until the treadmill reports its new speed.
    private var wantedSpeed: Double?

    @ObservationIgnored private(set) var lastAnswer = Date.distantPast
    /// About every second while the app runs, and with every answer.
    @ObservationIgnored var onUpdate: (() -> Void)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var sendingSpeed: Task<Void, Never>?
    @ObservationIgnored private var sending: Task<Void, Never>?

    /// With an example there is no connection at all.
    init(example: WalkSnapshot? = nil) {
        super.init()
        if let example {
            snapshot = example
            isLive = true
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private var isExample: Bool { snapshot?.isExample == true }
    var speed: Double { wantedSpeed ?? snapshot?.speed ?? 0 }

    /// While the app is on the display it asks again whenever the iPhone has been quiet. That also wakes the iPhone app.
    func resume() {
        guard !isExample, timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        ask()
    }

    func pause() {
        timer?.invalidate()
        timer = nil
    }

    private func tick(now: Date = .now) {
        let quiet = now.timeIntervalSince(lastAnswer)
        isLive = quiet < 7
        if quiet >= 2 { ask() }
        onUpdate?()
    }

    private func ask() {
        guard WCSession.default.activationState == .activated else { return }
        deliver(WatchCommand(kind: .refresh)) { _ in }
    }

    // MARK: Commands

    /// Only after a confirmation, or without a connection to the treadmill. What the button promised counts, not what the iPhone has
    /// reported since: a tap without a question must never start a connected belt.
    func start(isManual: Bool) { send(.start, isManual: isManual) }
    /// Stops the belt, the walk stays open.
    func pauseWalk() { send(.stop) }
    /// Stops the belt and saves the walk.
    func end() { send(.end) }

    private func send(_ kind: WatchCommand.Kind, isManual: Bool? = nil) {
        guard !isExample else { return }
        sendingSpeed?.cancel()
        wantedSpeed = nil
        problem = nil
        waitingFor = kind
        sending?.cancel()
        let isManual = isManual ?? (snapshot?.isManual == true)
        let command = WatchCommand(kind: kind, isDemo: snapshot?.isDemo, isManual: isManual)
        sending = Task { [weak self] in
            for _ in 0..<command.attempts {
                guard let self, !Task.isCancelled else { return }
                if await self.isDelivered(command) {
                    guard !Task.isCancelled else { return }
                    self.waitingFor = nil
                    WKInterfaceDevice.current().play(kind == .start ? .start : .stop)
                    return
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.waitingFor = nil
            let help = isManual ? "Versuch es noch einmal." : "Nimm die Fernbedienung."
            self.problem = kind == .start ? isManual ? "Das iPhone hat nicht geantwortet. \(help)" : "Das iPhone hat nicht geantwortet. Ist das Band trotzdem angelaufen, nimm die Fernbedienung."
                : "\(kind == .stop ? "Pause" : "Stopp") kam nicht an. \(help)"
            WKInterfaceDevice.current().play(.failure)
        }
    }

    /// False if there is no answer within two seconds.
    private func isDelivered(_ command: WatchCommand) async -> Bool {
        var isAnswered: Bool?
        deliver(command) { isAnswered = $0 }
        for _ in 0..<20 {
            if isAnswered == true { return true }
            try? await Task.sleep(for: .milliseconds(100))
            if isAnswered == false || Task.isCancelled { break }
        }
        return isAnswered == true
    }

    /// Waits a moment, so that holding the button sends one command and not twenty.
    func changeSpeed(by steps: Int) {
        guard let snapshot, snapshot.state == .walking, isLive else { return }
        let speed = snapshot.changed(speed, by: steps)
        wantedSpeed = speed
        sendingSpeed?.cancel()
        let isDemo = snapshot.isDemo
        let isManual = snapshot.isManual
        sendingSpeed = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.deliver(WatchCommand(kind: .speed, speed: speed, isDemo: isDemo, isManual: isManual)) { _ in }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.wantedSpeed = nil
        }
    }

    private func deliver(_ command: WatchCommand, done: @escaping @MainActor (Bool) -> Void) {
        guard !isExample, WCSession.default.activationState == .activated else { return done(false) }
        // WatchConnectivity answers on its own queue.
        let answer: @Sendable (WalkSnapshot?) -> Void = { [weak self] snapshot in
            Task { @MainActor in
                if let snapshot { self?.receive(snapshot) }
                done(snapshot != nil)
            }
        }
        WCSession.default.sendMessage(WatchMessage.pack(command), replyHandler: { answer(WatchMessage.unpack(WalkSnapshot.self, from: $0)) },
                                      errorHandler: { _ in answer(nil) })
    }

    private func receive(_ new: WalkSnapshot) {
        // Answers and messages can overtake each other.
        if let snapshot, new.sentAt < snapshot.sentAt { return }
        snapshot = new
        lastAnswer = .now
        isLive = true
        if new.isMoving == false, waitingFor == nil { problem = nil }
        onUpdate?()
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let last = WatchMessage.unpack(WalkSnapshot.self, from: session.receivedApplicationContext)
        Task { @MainActor in
            // An old state would show a walk that is long over.
            if let last, abs(last.sentAt.timeIntervalSinceNow) < 60, self.snapshot == nil { self.snapshot = last }
            self.ask()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let snapshot = WatchMessage.unpack(WalkSnapshot.self, from: message) else { return }
        Task { @MainActor in self.receive(snapshot) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.ask() }
    }
}
