import SwiftUI

struct WatchStartView: View {
    var start: (Double) -> Void
    @AppStorage("speed") private var speed = 4.0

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
                Button { start(speed) } label: { Label("Demo starten", systemImage: "play") }
                    .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.accent, height: 46 * scale, fontSize: 17 * scale))
            }
        }
    }
}
