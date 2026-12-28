import Foundation

/// What a walk needs from a treadmill. The real one (`BeltScanner`) and the simulated one (`DemoBelt`) both offer it,
/// so the demo runs through the same screens and the same code as a real walk.
protocol WalkBelt: AnyObject {
    /// Made up, every screen has to say so.
    var isDemo: Bool { get }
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
