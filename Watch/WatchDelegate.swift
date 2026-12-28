import HealthKit
import WatchKit

/// Owns what has to work without a screen: the iPhone can open the app for a walk while the wrist is down.
@MainActor
final class WatchDelegate: NSObject, WKApplicationDelegate {
    let phone = PhoneLink(example: StartScreen.name.flatMap(WalkSnapshot.example))
    let pulse = PulseMeter()
    private var isInBackground = false

    override init() {
        super.init()
        phone.onUpdate = { [weak self] in self?.update() }
    }

    private func update() {
        pulse.update(phone)
        // The workout session kept the app going, now it may rest.
        if isInBackground, !pulse.isRunning { phone.pause() }
    }

    func moved(toBackground isInBackground: Bool) {
        self.isInBackground = isInBackground
        if isInBackground, !pulse.isRunning { phone.pause() } else { phone.resume() }
    }

    /// The iPhone asks for this when a real walk starts, see `WatchLink.openWatchApp`.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        pulse.start()
        phone.resume()
    }

    func handleActiveWorkoutRecovery() {
        pulse.recover()
        phone.resume()
    }
}
