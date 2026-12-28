import SwiftUI

/// How the training screen is arranged. Upright everything is stacked. On its side the ring fills the left
/// half, to be read from the belt, and the controls stand beside it, so that stopping never needs scrolling.
struct WalkLayout<Top: View, Metrics: View, Controls: View, Buttons: View>: View {
    var seconds: Double
    var steps: Double
    var isMoving: Bool
    var status: String
    var warning: String?
    /// About how many steps it is today.
    var day: String?
    @ViewBuilder var top: Top
    /// Gets the size of the numbers.
    @ViewBuilder var metrics: (CGFloat) -> Metrics
    /// True if there is only room for the most important.
    @ViewBuilder var controls: (Bool) -> Controls
    @ViewBuilder var buttons: Buttons
    /// Compact on every iPhone that lies on its side.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        Group {
            if verticalSizeClass == .compact { sideways } else { upright }
        }
        .background(.black)
    }

    private var upright: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                top
                Text(Format.clock(seconds)).numberStyle(52)
                statusText(17)
                dayText(14)
            }
            Spacer(minLength: 10)
            BeltRing(progress: Lap.progress(steps), steps: steps, isMoving: isMoving, lineWidth: 18, numberSize: 84)
                .frame(minHeight: 150, maxHeight: 236)
                .frame(maxWidth: 380)
            Spacer(minLength: 10)
            HStack { metrics(34) }.padding(.horizontal, 14)
            Spacer(minLength: 10)
            warningText.padding(.bottom, warning == nil ? 0 : 10)
            controls(false)
            Spacer(minLength: 10)
            HStack(spacing: 12) { buttons }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var sideways: some View {
        HStack(spacing: 24) {
            VStack(spacing: 8) {
                BeltRing(progress: Lap.progress(steps), steps: steps, isMoving: isMoving, lineWidth: 22, numberSize: 120)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                statusText(20)
                dayText(16)
                warningText
            }
            VStack(spacing: 0) {
                top
                Text(Format.clock(seconds)).numberStyle(68)
                Spacer(minLength: 4)
                HStack { metrics(28) }
                Spacer(minLength: 4)
                controls(true)
                Spacer(minLength: 4)
                HStack(spacing: 12) { buttons }
            }
            .frame(width: 300)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func statusText(_ size: CGFloat) -> some View {
        Text(status).font(.system(size: size)).monospacedDigit().foregroundStyle(Theme.label).lineLimit(1).minimumScaleFactor(0.7)
    }

    @ViewBuilder
    private func dayText(_ size: CGFloat) -> some View {
        if let day {
            Text(day).font(.system(size: size)).monospacedDigit().foregroundStyle(Theme.label).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private var warningText: some View {
        if let warning {
            Text(warning).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.end)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
