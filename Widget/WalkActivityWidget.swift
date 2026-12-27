import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PadBuddyWidgets: WidgetBundle {
    var body: some Widget {
        WalkActivityWidget()
    }
}

struct WalkActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivity.self) { context in
            LockScreenWalk(status: context.state, isStale: context.isStale)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let status = context.state
            let isStale = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        StepCount(status: status, size: 40)
                        StepsLabel(size: 15)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 4) {
                        WalkClock(status: status, isStale: isStale, size: 30, width: 116, alignment: .trailing)
                        SpeedOrState(status: status, isStale: isStale)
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
                Logo(width: 26)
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
                    LapRing(status: status)
                }
            }
            .keylineTint(Theme.accent)
        }
    }
}

private extension WalkStatus {
    /// The numbers no longer follow the belt.
    func isOutdated(isStale: Bool) -> Bool { phase == .disconnected || (isStale && phase != .paused) }

    /// The belt runs and the app can stop it.
    func isLive(isStale: Bool) -> Bool { !isStale && (phase == .walking || phase == .starting) }
}

private struct LockScreenWalk: View {
    var status: WalkStatus
    var isStale: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Logo(width: 24)
                    Text("PadBuddy").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                }
                Spacer(minLength: 8)
                SpeedOrState(status: status, isStale: isStale)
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

    var body: some View {
        if status.isOutdated(isStale: isStale) {
            Text("Keine Verbindung").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.end)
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

    var body: some View {
        ZStack {
            Circle().stroke(Theme.surfaceHigh, lineWidth: 4)
            Circle().trim(from: 0, to: Lap.progress(Double(status.steps)))
                .stroke(status.phase == .paused ? Theme.label : Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(2)
        .frame(width: 24, height: 24)
        .accessibilityElement()
        .accessibilityLabel("\(status.steps) Schritte")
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
