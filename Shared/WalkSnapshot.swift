import Foundation

/// The state of the walk on the iPhone, as the watch shows it. The iPhone holds the connection to the treadmill,
/// the watch only displays and asks.
struct WalkSnapshot: Codable, Equatable {
    enum State: String, Codable {
        /// The iPhone does not know a treadmill yet.
        case noBelt
        case bluetoothOff, disconnected, connecting
        case ready, starting, walking, ending, paused
    }

    /// The walk that has just ended and was saved on the iPhone.
    struct Finished: Codable, Equatable {
        var id: UUID
        var end: Date
        var seconds: Double
        var steps: Double
        var kilometers: Double
        var calories: Double
        /// Optional, so both sides still understand each other if only one has been updated. The same goes for the others.
        var isDemo: Bool?
    }

    var state: State
    var beltName: String?
    var speed = 0.0
    var slowest: Double?
    var fastest: Double?
    var seconds = 0.0
    var steps = 0.0
    var kilometers = 0.0
    var calories = 0.0
    /// The treadmill would accept a start right now.
    var canStart = false
    /// What went wrong, from the treadmill or because a command was refused.
    var message: String?
    var finished: Finished?
    /// Made up, for pictures.
    var isExample = false
    /// The walk on the iPhone runs on a simulated treadmill, commands work as usual.
    var isDemo: Bool?
    /// The iPhone is not connected to a treadmill, the user operates it and sets the speed.
    var isManual: Bool?
    /// The setting on the iPhone.
    var measuresPulse: Bool?
    var sentAt = Date.now

    var isMadeUp: Bool { isExample || isDemo == true }
    var isMoving: Bool { [.starting, .walking, .ending].contains(state) }
    /// Also true if the connection to the treadmill is gone in the middle of a walk.
    var hasWalk: Bool { isMoving || state == .paused || seconds > 0 }
    var hasBelt: Bool { isMoving || state == .ready || state == .paused }

    func isSame(as other: WalkSnapshot?) -> Bool {
        guard var other else { return false }
        other.sentAt = sentAt
        return self == other
    }

    /// One tap on plus or minus, inside the range of the treadmill.
    func changed(_ speed: Double, by steps: Int) -> Double {
        min(fastest ?? speed, max(slowest ?? speed, WalkMath.changed(speed, by: steps)))
    }
}

/// What the watch asks the iPhone to do.
struct WatchCommand: Codable, Equatable {
    enum Kind: String, Codable {
        /// Only send the current state.
        case refresh
        case start, stop, speed
        /// Stop the treadmill and save the walk.
        case end
    }

    var kind: Kind
    var speed: Double?
    /// The watch showed a demo when this was tapped.
    var isDemo: Bool?
    /// The watch showed a walk without a connection when this was tapped.
    var isManual: Bool?
    var sentAt = Date.now

    /// A stop is always obeyed. Whatever moves the treadmill or changes its speed must be fresh: a message that was
    /// stuck on the way must not start it when nobody expects that anymore.
    func isTimely(now: Date = .now) -> Bool {
        switch kind {
        case .refresh, .stop, .end: true
        case .start, .speed: abs(now.timeIntervalSince(sentAt)) <= 5
        }
    }

    /// A tap in the demo or without a connection must never move the real treadmill, not even if that walk has just ended.
    /// A stop always counts.
    func isMeant(forDemo isDemo: Bool, manual isManual: Bool = false) -> Bool {
        switch kind {
        case .refresh, .stop, .end: true
        case .start, .speed: (self.isDemo ?? false) == isDemo && (self.isManual ?? false) == isManual
        }
    }

    /// Only commands that do no harm when they arrive twice are sent again.
    var attempts: Int { kind == .stop || kind == .end ? 4 : 1 }
}

/// Both as one entry of a WatchConnectivity message.
enum WatchMessage {
    private static let key = "padbuddy"

    static func pack(_ value: some Encodable) -> [String: Any] {
        (try? JSONEncoder().encode(value)).map { [key: $0] } ?? [:]
    }

    /// Nil also if the other side has a version that does not fit.
    static func unpack<T: Decodable>(_ type: T.Type, from message: [String: Any]) -> T? {
        (message[key] as? Data).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
