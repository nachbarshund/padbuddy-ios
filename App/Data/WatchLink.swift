import Foundation
import HealthKit
import WatchConnectivity

/// The iPhone side of the connection to the watch: passes on commands and sends the state of the walk.
/// A message from the watch wakes the app in the background, so this has to exist from the start of the app.
@MainActor
final class WatchLink: NSObject {
    /// Carries out a command and returns the state after it.
    private let handle: (WatchCommand) -> WalkSnapshot
    private let current: () -> WalkSnapshot
    private let health = HKHealthStore()
    private var lastSent: WalkSnapshot?
    private var lastContext: WalkSnapshot?

    init(current: @escaping () -> WalkSnapshot, handle: @escaping (WatchCommand) -> WalkSnapshot) {
        self.current = current
        self.handle = handle
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Brings the app up on the watch, where it starts to measure the pulse. Only for a real walk: the watch has to answer with a
    /// workout session, and that leaves energy and exercise minutes in Health.
    func openWatchApp() {
        guard WCSession.isSupported(), HKHealthStore.isHealthDataAvailable() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .walking
        configuration.locationType = .indoor
        // If it fails, the app can still be opened by hand.
        health.startWatchApp(with: configuration) { _, _ in }
    }

    /// Called about every second. Sends only what is new.
    func update() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let snapshot = current()
        if session.isReachable {
            guard !snapshot.isSame(as: lastSent) else { return }
            lastSent = snapshot
            session.sendMessage(WatchMessage.pack(snapshot), replyHandler: nil) { [weak self] _ in
                // Send it again next time.
                Task { @MainActor in self?.lastSent = nil }
            }
        } else if snapshot.state != lastContext?.state || snapshot.finished != lastContext?.finished {
            // The watch app is closed. It finds the last state when it opens.
            lastContext = snapshot
            try? session.updateApplicationContext(WatchMessage.pack(snapshot))
        }
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.update() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Another watch took over.
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.lastSent = nil
            self.update()
        }
    }

    // On the main queue instead of in a task, so that commands keep their order.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let command = WatchMessage.unpack(WatchCommand.self, from: message)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                replyHandler(WatchMessage.pack(command.map(self.handle) ?? self.current()))
            }
        }
    }
}
