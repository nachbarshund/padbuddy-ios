import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PadBuddyWidgets: WidgetBundle {
    var body: some Widget {
        WalkActivityWidget()
        DayStepsWidget()
    }
}

struct WalkActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivity.self) { context in
            WalkBanner(status: context.state, isStale: context.isStale, isDemo: context.attributes.isDemo == true)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let status = context.state
            let isStale = context.isStale
            let isDemo = context.attributes.isDemo == true
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        StepCount(status: status, size: 40)
                        HStack(spacing: 8) {
                            StepsLabel(size: 15)
                            if isDemo { DemoBadge(size: 11) }
                        }
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 4) {
                        WalkClock(status: status, isStale: isStale, size: 30, width: 116, alignment: .trailing)
                        SpeedOrState(status: status, isStale: isStale, isDemo: isDemo)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 12) {
                        BeltLine(steps: status.steps, isMoving: status.isLive(isStale: isStale))
                        if status.isLive(isStale: isStale) {
                            Button(intent: StopBeltIntent()) {
                                Label("Band stoppen", systemImage: "stop.fill")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Theme.end, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
                }
            } compactLeading: {
                if isDemo { DemoBadge(size: 10) } else { Logo(width: 26) }
            } compactTrailing: {
                if status.isOutdated(isStale: isStale) {
                    OutdatedSign()
                } else {
                    StepCount(status: status, size: 17)
                }
            } minimal: {
                if status.isOutdated(isStale: isStale) {
                    OutdatedSign()
                } else {
                    LapRing(status: status, isDemo: isDemo)
                }
            }
            .keylineTint(Theme.accent)
        }
        .withWatchLayout()
    }
}

private extension WidgetConfiguration {
    /// Without this the watch puts the two small parts of the Dynamic Island next to each other.
    func withWatchLayout() -> some WidgetConfiguration {
        if #available(iOS 18.0, *) {
            return supplementalActivityFamilies([.small])
        } else {
            return self
        }
    }
}

private extension WalkStatus {
    /// The numbers no longer follow the belt.
    func isOutdated(isStale: Bool) -> Bool { phase == .disconnected || (isStale && phase != .paused) }

    /// The belt runs and the app can stop it.
    func isLive(isStale: Bool) -> Bool { !isStale && (phase == .walking || phase == .starting) }
}

/// The Lock Screen of the iPhone, or the card on the watch.
private struct WalkBanner: View {
    var status: WalkStatus
    var isStale: Bool
    var isDemo: Bool

    var body: some View {
        if #available(iOS 18.0, *) {
            FamilyWalk(status: status, isStale: isStale, isDemo: isDemo)
        } else {
            LockScreenWalk(status: status, isStale: isStale, isDemo: isDemo)
        }
    }
}

@available(iOS 18.0, *)
private struct FamilyWalk: View {
    var status: WalkStatus
    var isStale: Bool
    var isDemo: Bool
    @Environment(\.activityFamily) private var family

    var body: some View {
        if family == .small {
            WatchCard(status: status, isStale: isStale, isDemo: isDemo)
        } else {
            LockScreenWalk(status: status, isStale: isStale, isDemo: isDemo)
        }
    }
}

/// Time and steps on the watch, from 152 x 69.5 points. CarPlay shows it too, so there is no button.
private struct WatchCard: View {
    var status: WalkStatus
    var isStale: Bool
    var isDemo: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                WalkIcon.duration.view(size: 16).frame(width: 18)
                clock
                    .numberStyle(24)
                    .foregroundStyle(isCurrent ? .white : Theme.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isDemo { DemoBadge(size: 10) }
            }
            HStack(spacing: 6) {
                WalkIcon.steps.view(size: 16).frame(width: 18)
                Text(Format.whole(Double(status.steps)))
                    .numberStyle(24)
                    .foregroundStyle(isCurrent ? .white : Theme.label)
                    .contentTransition(.numericText(value: Double(status.steps)))
                    .accessibilityLabel("\(status.steps) Schritte")
                Text(note.text)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(note.color)
                    .fixedSize()
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var isCurrent: Bool { status.isLive(isStale: isStale) }

    /// The watch gets updates late while the wrist is down, so a real walk keeps its clock running and only the steps
    /// are marked as old. A demo stands still in the background, and so does its clock.
    private var clock: Text {
        if let start = status.clockStart, !(isDemo && isStale) {
            return Text(timerInterval: start...start.addingTimeInterval(12 * 3600), countsDown: false)
        }
        return Text(Format.clock(Double(status.seconds)))
    }

    private var note: (text: String, color: Color) {
        switch status.phase {
        case .disconnected: ("getrennt", Theme.end)
        case .paused: ("Pause", Theme.label)
        case .starting, .walking: isStale ? ("zuletzt", Theme.end) : ("Schritte", Theme.label)
        }
    }
}

private struct LockScreenWalk: View {
    var status: WalkStatus
    var isStale: Bool
    var isDemo: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Logo(width: 24)
                    Text("PadBuddy").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    if isDemo { DemoBadge(size: 11) }
                }
                Spacer(minLength: 8)
                SpeedOrState(status: status, isStale: isStale, isDemo: isDemo)
                HStack(spacing: 5) {
                    WalkIcon.calories.view(size: 15)
                    Text("\(status.calories) kcal").font(.system(size: 15)).monospacedDigit().foregroundStyle(Theme.label)
                }
                .padding(.leading, 6)
            }
            HStack {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    StepCount(status: status, size: 50)
                    StepsLabel(size: 16)
                }
                Spacer(minLength: 8)
                if status.isLive(isStale: isStale) {
                    Button(intent: StopBeltIntent()) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 48, height: 48)
                            .background(Theme.end, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Laufband stoppen")
                }
            }
            .frame(height: 50)
            HStack(spacing: 12) {
                WalkClock(status: status, isStale: isStale, size: 17, width: 66, alignment: .leading)
                BeltLine(steps: status.steps, isMoving: status.isLive(isStale: isStale))
                Text("\(Format.kilometers(status.kilometers)) km").font(.system(size: 17)).monospacedDigit().foregroundStyle(Theme.label)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

private struct StepCount: View {
    var status: WalkStatus
    var size: CGFloat

    var body: some View {
        Text(Format.whole(Double(status.steps)))
            .numberStyle(size)
            .foregroundStyle(status.phase == .walking || status.phase == .starting ? .white : Theme.label)
            .contentTransition(.numericText(value: Double(status.steps)))
            .accessibilityLabel("\(status.steps) Schritte")
    }
}

private struct StepsLabel: View {
    var size: CGFloat

    var body: some View {
        HStack(spacing: 6) {
            WalkIcon.steps.view(size: size)
            Text("Schritte").font(.system(size: size)).foregroundStyle(Theme.label)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// Ticks on its own while walking. A running text takes all the width it can get, so it has a fixed one.
private struct WalkClock: View {
    var status: WalkStatus
    var isStale: Bool
    var size: CGFloat
    var width: CGFloat
    var alignment: Alignment

    var body: some View {
        clock
            .numberStyle(size)
            .foregroundStyle(.white)
            .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
            .frame(width: width, alignment: alignment)
    }

    private var clock: Text {
        if let start = status.clockStart, !isStale {
            return Text(timerInterval: start...start.addingTimeInterval(12 * 3600), countsDown: false)
        }
        return Text(Format.clock(Double(status.seconds)))
    }
}

/// The speed, or why there is none.
private struct SpeedOrState: View {
    var status: WalkStatus
    var isStale: Bool
    var isDemo: Bool

    var body: some View {
        if status.isOutdated(isStale: isStale) {
            Text(isDemo ? "Demo angehalten" : "Keine Verbindung").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.end)
        } else if status.phase == .walking {
            HStack(spacing: 5) {
                WalkIcon.speed.view(size: 15)
                Text("\(Format.speed(status.speed)) km/h").font(.system(size: 15)).monospacedDigit().foregroundStyle(Theme.label)
            }
        } else {
            Text(status.phase == .paused ? "Pause" : "Band läuft an").font(.system(size: 15)).foregroundStyle(Theme.label)
        }
    }
}

/// The belt from the side. Like the ring in the app it fills up once every 1,000 steps.
private struct BeltLine: View {
    var steps: Int
    var isMoving: Bool

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.surfaceHigh)
                Rectangle().fill(isMoving ? Theme.accent : Theme.label)
                    .overlay {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: space.size.height / 2))
                            path.addLine(to: CGPoint(x: space.size.width, y: space.size.height / 2))
                        }
                        .stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: space.size.height, dash: [3, 17], dashPhase: -8))
                    }
                    .frame(width: space.size.width * Lap.progress(Double(steps)))
                    .clipped()
            }
        }
        .clipShape(Capsule())
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

/// The ring of the app, small.
private struct LapRing: View {
    var status: WalkStatus
    var isDemo: Bool

    var body: some View {
        ZStack {
            Circle().stroke(Theme.surfaceHigh, lineWidth: 4)
            Circle().trim(from: 0, to: Lap.progress(Double(status.steps)))
                .stroke(status.phase == .paused ? Theme.label : Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            // There is no room for the whole word.
            if isDemo { Text("D").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent) }
        }
        .padding(2)
        .frame(width: 24, height: 24)
        .accessibilityElement()
        .accessibilityLabel(isDemo ? "Demo, \(status.steps) Schritte" : "\(status.steps) Schritte")
    }
}

private struct OutdatedSign: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Theme.end)
            .accessibilityLabel("Keine Verbindung")
    }
}
