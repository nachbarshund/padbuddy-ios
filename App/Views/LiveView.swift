import SwiftUI

struct LiveView: View {
    var runner: WalkRunner
    var finish: () -> Void

    var body: some View {
        let walk = runner.walk
        WalkLayout(seconds: walk.seconds, steps: walk.steps, isMoving: !runner.isPaused, status: runner.isPaused ? "Pause" : Lap.text(walk.steps)) {
            DemoBadge()
        } metrics: { size in
            Metric(icon: .distance, value: Format.kilometers(walk.kilometers), unit: "km", size: size)
            Spacer(minLength: 4)
            Metric(icon: .pulse, value: Format.whole(walk.pulse), unit: "Puls", size: size)
            Spacer(minLength: 4)
            Metric(icon: .calories, value: Format.whole(walk.calories), unit: "kcal aktiv", size: size)
        } controls: { isTight in
            SpeedControl(speed: walk.speed, numberSize: isTight ? 40 : 48, buttonSize: 56) { runner.changeSpeed(by: $0) }
                .padding(.horizontal, 16)
                .padding(.vertical, isTight ? 8 : 14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
        } buttons: {
            Button(action: finish) { Label("Beenden", systemImage: "xmark") }
                .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surface))
            Button { runner.togglePause() } label: {
                Label(runner.isPaused ? "Weiter" : "Pause", systemImage: runner.isPaused ? "play.fill" : "pause.fill")
            }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
        }
    }
}
