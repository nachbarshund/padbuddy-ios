import ActivityKit
import AppIntents

/// The Live Activity, known to the app that fills it and to the extension that draws it.
struct WalkActivity: ActivityAttributes {
    typealias ContentState = WalkStatus

    /// Nothing is real. Missing in activities that an older version has left.
    var isDemo: Bool?
    /// No treadmill is connected, the button only pauses the walk.
    var isManual: Bool?
}

/// The stop button on the Lock Screen and in the Dynamic Island. iOS runs it inside the app, which holds the connection.
/// There is no button to start: that needs the confirmation in the app.
struct StopBeltIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Laufband stoppen"
    static let isDiscoverable = false

    /// Set while a walk is open.
    @MainActor static var stop: (@MainActor () -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        if let stop = Self.stop {
            stop()
        } else {
            // The app was closed in between and has no connection. Says so instead of pretending to stop.
            for activity in Activity<WalkActivity>.activities {
                var status = activity.content.state
                status.phase = .disconnected
                status.clockStart = nil
                await activity.update(ActivityContent(state: status, staleDate: nil))
            }
        }
        return .result()
    }
}
