import SwiftUI

struct LiveView: View {
    var runner: WalkRunner
    var finish: () -> Void

    var body: some View {
        let walk = runner.walk
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                DemoBadge()
                Text(Format.clock(walk.seconds)).numberStyle(52)
                Text(runner.isPaused ? "Pause" : "noch \(Format.clock(walk.remainingSeconds))")
                    .font(.system(size: 17)).monospacedDigit().foregroundStyle(Theme.label)
            }
            Spacer(minLength: 12)
            BeltRing(progress: walk.progress, steps: walk.steps, isMoving: !runner.isPaused, lineWidth: 18, numberSize: 84)
                .frame(height: 236)
                .frame(maxWidth: 380)
            Spacer(minLength: 12)
            HStack {
                Metric(icon: .distance, value: Format.kilometers(walk.kilometers), unit: "km", size: 34)
                Spacer(minLength: 4)
                Metric(icon: .pulse, value: Format.whole(walk.pulse), unit: "Puls", size: 34)
                Spacer(minLength: 4)
                Metric(icon: .calories, value: Format.whole(walk.calories), unit: "kcal aktiv", size: 34)
            }
            .padding(.horizontal, 14)
            Spacer(minLength: 12)
            SpeedControl(speed: walk.speed, numberSize: 48, buttonSize: 56) { runner.changeSpeed(by: $0) }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
            Spacer(minLength: 12)
            HStack(spacing: 12) {
                Button(action: finish) { Label("Beenden", systemImage: "xmark") }
                    .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surface))
                Button { runner.togglePause() } label: {
                    Label(runner.isPaused ? "Weiter" : "Pause", systemImage: runner.isPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.black)
        .onChange(of: walk.isDone) { _, isDone in
            if isDone { finish() }
        }
    }
}
