import SwiftUI

@main
struct PadBuddyWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchDelegate

    var body: some Scene {
        WindowGroup { WatchRootView(phone: delegate.phone, pulse: delegate.pulse) { delegate.moved(toBackground: $0) }.tint(Theme.accent) }
    }
}

/// Always shows what happens on the iPhone: a walk, its result, or whether one can be started.
struct WatchRootView: View {
    var phone: PhoneLink
    var pulse: PulseMeter
    var moved: (_ toBackground: Bool) -> Void
    @Environment(\.scenePhase) private var scenePhase
    /// The result that was closed with "Fertig".
    @AppStorage("closedWalk") private var closedWalk = ""

    var body: some View {
        ZStack {
            if let snapshot = phone.snapshot, snapshot.hasWalk {
                WatchWalkView(phone: phone, snapshot: snapshot, beats: pulse.beats)
            } else if let snapshot = phone.snapshot, let walk = snapshot.finished, isNew(walk) {
                WatchDoneView(walk: walk, isDemo: snapshot.isExample || walk.isDemo == true) { closedWalk = walk.id.uuidString }
            } else {
                WatchStartView(phone: phone)
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // With the wrist down the app is inactive but may still be on the display.
            moved(phase == .background)
        }
    }

    private func isNew(_ walk: WalkSnapshot.Finished) -> Bool {
        walk.id.uuidString != closedWalk && abs(walk.end.timeIntervalSinceNow) < 600
    }
}

extension WalkSnapshot {
    /// Made-up states for pictures.
    static func example(_ name: String) -> WalkSnapshot? {
        var walk = Walk(speed: 3, body: BodyData())
        walk.advance(by: 1930)
        var snapshot = WalkSnapshot(state: .ready, beltName: "Beispiel-Laufband", slowest: 1, fastest: 6, canStart: true, isExample: true)
        switch name {
        case "ready": break
        case "live", "control":
            snapshot.state = .walking
            snapshot.speed = walk.speed
            snapshot.seconds = walk.seconds
            snapshot.steps = walk.steps
            snapshot.kilometers = walk.kilometers
            snapshot.calories = walk.calories
        case "done":
            snapshot.finished = Finished(id: UUID(), end: .now, seconds: walk.seconds, steps: walk.steps, kilometers: walk.kilometers, calories: walk.calories)
        default: return nil
        }
        return snapshot
    }
}
