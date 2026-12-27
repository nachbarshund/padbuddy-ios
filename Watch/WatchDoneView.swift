import SwiftUI

struct WatchDoneView: View {
    var walk: WalkSnapshot.Finished
    var isExample: Bool
    var close: () -> Void

    var body: some View {
        WatchScreen { scale in
            HStack(spacing: 5 * scale) {
                Image(systemName: "checkmark.circle").font(.system(size: 15 * scale, weight: .semibold)).foregroundStyle(Theme.accent)
                Text("Geschafft").font(.system(size: 14 * scale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
        } content: { scale in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                BeltRing(progress: 1, steps: walk.steps, isMoving: false, lineWidth: 9 * scale, numberSize: 34 * scale)
                    .frame(height: 81 * scale)
                Spacer(minLength: 0)
                HStack {
                    Metric(icon: .duration, value: Format.clock(walk.seconds), unit: "Dauer", size: 15 * scale)
                    Spacer(minLength: 2)
                    Metric(icon: .distance, value: Format.kilometers(walk.kilometers), unit: "km", size: 15 * scale)
                    Spacer(minLength: 2)
                    Metric(icon: .calories, value: Format.whole(walk.calories), unit: "kcal", size: 15 * scale)
                }
                .padding(.horizontal, 4 * scale)
                Spacer(minLength: 0)
                if isExample {
                    DemoBadge(size: 10 * scale)
                } else {
                    Text("Auf dem iPhone gespeichert").font(.system(size: 12 * scale)).foregroundStyle(Theme.label)
                }
                Spacer(minLength: 0)
                Button("Fertig", action: close)
                    .buttonStyle(WatchButtonStyle(foreground: .white, background: Theme.surface, height: 40 * scale, fontSize: 16 * scale))
            }
        }
    }
}
