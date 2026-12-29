import Foundation

/// What a walk needs from a treadmill. The real one (`BeltScanner`), the simulated one (`DemoBelt`) and the one without a connection
/// (`ManualBelt`) all offer it, so every walk runs through the same screens and the same code.
protocol WalkBelt: AnyObject {
    /// Made up, every screen has to say so.
    var isDemo: Bool { get }
    /// Not connected: the walk is real, but the user operates the treadmill and sets its speed in the app.
    var isManual: Bool { get }
    var savedName: String? { get }
    /// Connected, and it takes commands.
    var isReady: Bool { get }
    var isMoving: Bool { get }
    var canStart: Bool { get }
    var speed: Double { get }
    var speedRange: ClosedRange<Double>? { get }
    var message: String? { get }
    /// The time of the last message. Only the demo can run faster than the real time.
    var clock: Date { get }
    var onData: ((TreadmillData) -> Void)? { get set }
    var onSilence: (() -> Void)? { get set }

    func startBelt()
    func stopBelt()
    func setSpeed(_ speed: Double)
}

extension WalkBelt {
    var isManual: Bool { false }
}
