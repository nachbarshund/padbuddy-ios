import SwiftUI

struct WatchDoneView: View {
    var record: WalkRecord
    var close: () -> Void

    var body: some View {
        WatchScreen { scale in
            HStack(spacing: 5 * scale) {
                Image(systemName: "checkmark.circle").font(.system(size: 15 * scale, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(record.progress >= 1 ? "Geschafft" : "Beendet").font(.system(size: 14 * scale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
        } content: { scale in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                BeltRing(progress: record.progress, steps: record.steps, isMoving: false, lineWidth: 9 * scale, numberSize: 34 * scale)
                    .frame(height: 81 * scale)
                Spacer(minLength: 0)
                HStack {
                    Metric(icon: .duration, value: Format.clock(record.seconds), unit: "Dauer", size: 15 * scale)
                    Spacer(minLength: 2)
                    Metric(icon: .distance, value: Format.kilometers(record.kilometers), unit: "km", size: 15 * scale)
                    Spacer(minLength: 2)
                    Metric(icon: .calories, value: Format.whole(record.calories), unit: "kcal", size: 15 * scale)
                }
                .padding(.horizontal, 4 * scale)
                Spacer(minLength: 0)
                Text("Demo, nicht in Health").font(.system(size: 12 * scale)).foregroundStyle(Theme.label)
                Spacer(minLength: 0)
                Button("Fertig", action: close)
                    .buttonStyle(WatchButtonStyle(foreground: .white, background: Theme.surface, height: 40 * scale, fontSize: 16 * scale))
            }
        }
    }
}
