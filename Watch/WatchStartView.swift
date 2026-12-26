import SwiftUI

struct WatchStartView: View {
    var start: (Double, Int) -> Void
    @AppStorage("speed") private var speed = 4.0
    @AppStorage("minutes") private var minutes = 45
    private let choices = [15, 30, 45, 60]

    var body: some View {
        WatchScreen { scale in
            HStack(spacing: 5 * scale) {
                Logo(width: 20 * scale)
                Text("PadBuddy").font(.system(size: 14 * scale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
        } content: { scale in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                SpeedControl(speed: speed, numberSize: 50 * scale, buttonSize: 42 * scale, buttonColor: Theme.surface) {
                    speed = WalkMath.changed(speed, by: $0)
                }
                .modifier(CrownSpeed(speed: speed) { speed = $0 })
                Spacer(minLength: 0)
                HStack {
                    Button(action: nextDuration) {
                        HStack(spacing: 4 * scale) {
                            WalkIcon.duration.view(size: 13 * scale)
                            Text("\(minutes)").numberStyle(18 * scale)
                            Text("min").font(.system(size: 11 * scale)).foregroundStyle(Theme.label)
                        }
                        .padding(.horizontal, 9 * scale)
                        .frame(height: 30 * scale)
                        .background(Theme.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Ändert die Dauer")
                    Spacer(minLength: 4)
                    HStack(spacing: 4 * scale) {
                        WalkIcon.steps.view(size: 13 * scale)
                        Text("≈ \(Format.whole(WalkMath.steps(speed: speed, minutes: Double(minutes), body: BodyData())))").numberStyle(18 * scale)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Etwa \(Format.whole(WalkMath.steps(speed: speed, minutes: Double(minutes), body: BodyData()))) Schritte")
                }
                .padding(.horizontal, 4 * scale)
                Spacer(minLength: 0)
                Button { start(speed, minutes) } label: { Label("Demo starten", systemImage: "play") }
                    .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.accent, height: 46 * scale, fontSize: 17 * scale))
            }
        }
    }

    private func nextDuration() {
        let index = choices.firstIndex(of: minutes) ?? -1
        minutes = choices[(index + 1) % choices.count]
    }
}
