import ActivityKit
import UIKit

/// Shows a walk in the Dynamic Island and on the Lock Screen. In the background the messages from the belt
/// wake the app, and every message can bring an update.
@MainActor
final class LiveWalk {
    private let isDemo: Bool
    private let isManual: Bool
    private var activity: Activity<WalkActivity>?
    private var pacer = WalkStatusPacer()
    /// Swiped away or ended by iOS: it does not come back during this walk.
    private var isDismissed = false
    /// One after the other, so an old state never overwrites a new one.
    private var lastTask: Task<Void, Never>?

    /// `continues` takes over what is still on the Lock Screen after iOS has closed the app.
    init(isDemo: Bool, isManual: Bool, continues: Bool) {
        self.isDemo = isDemo
        self.isManual = isManual
        if continues { activity = Self.manualActivity }
    }

    func show(_ status: WalkStatus, now: Date = .now) {
        guard !isDismissed else { return }
        // The start did not work out, there is nothing to show.
        if status.phase == .paused, status.seconds == 0 { return end() }
        guard let activity else { return begin(status, now: now) }
        guard activity.activityState == .active || activity.activityState == .stale else {
            isDismissed = true
            return
        }
        guard let next = pacer.next(status, now: now) else { return }
        enqueue { await activity.update(ActivityContent(state: next, staleDate: next.staleDate(now: now))) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        enqueue { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// iOS only allows this while the app is open. If it is not, the next message tries again.
    private func begin(_ status: WalkStatus, now: Date) {
        guard status.phase == .starting || status.phase == .walking,
              UIApplication.shared.applicationState == .active, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        pacer = WalkStatusPacer()
        guard let first = pacer.next(status, now: now) else { return }
        activity = try? Activity.request(attributes: WalkActivity(isDemo: isDemo, isManual: isManual), content: ActivityContent(state: first, staleDate: first.staleDate(now: now)))
    }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = lastTask
        lastTask = Task {
            await previous?.value
            await work()
        }
    }

    private static var manualActivity: Activity<WalkActivity>? {
        Activity<WalkActivity>.activities.first { $0.attributes.isManual == true && ($0.activityState == .active || $0.activityState == .stale) }
    }

    /// Left over if iOS closed the app during a walk. Only a walk without a connection can go on.
    static func endLeftovers(keepsManual: Bool) {
        let kept = keepsManual ? manualActivity?.id : nil
        for activity in Activity<WalkActivity>.activities where activity.id != kept {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
