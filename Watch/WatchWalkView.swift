import SwiftUI

/// The running walk, the controls are one swipe or tap away.
struct WatchWalkView: View {
    var runner: WalkRunner
    var finish: () -> Void
    @State private var page = StartScreen.name == "control" ? Page.control : .live

    private enum Page { case live, control }

    var body: some View {
        TabView(selection: $page) {
            live.tag(Page.live)
            control.tag(Page.control)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .onChange(of: runner.walk.isDone) { _, isDone in
            if isDone { finish() }
        }
    }

    private func clock(_ scale: CGFloat) -> some View {
        Text(Format.clock(runner.walk.seconds)).numberStyle(22 * scale)
    }

    private var live: some View {
        let walk = runner.walk
        return WatchScreen(leading: clock) { scale in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                BeltRing(progress: walk.progress, steps: walk.steps, isMoving: !runner.isPaused, lineWidth: 10 * scale, numberSize: 41 * scale)
                    .frame(height: 108 * scale)
                Spacer(minLength: 0)
                HStack {
                    Metric(icon: .speed, value: Format.speed(walk.speed), unit: "km/h", size: 20 * scale)
                    Spacer(minLength: 2)
                    Metric(icon: .pulse, value: Format.whole(walk.pulse), unit: "Puls", size: 20 * scale)
                    Spacer(minLength: 2)
                    Metric(icon: .calories, value: Format.whole(walk.calories), unit: "kcal", size: 20 * scale)
                }
                .padding(.horizontal, 10 * scale)
                .padding(.bottom, 4 * scale)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation { page = .control } }
        .accessibilityAction(named: "Zur Steuerung") { page = .control }
    }

    private var control: some View {
        WatchScreen(leading: clock) { scale in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                SpeedControl(speed: runner.walk.speed, numberSize: 46 * scale, buttonSize: 42 * scale, buttonColor: Theme.surface) {
                    runner.changeSpeed(by: $0)
                }
                .modifier(CrownSpeed(speed: runner.walk.speed) { runner.setSpeed($0) })
                Spacer(minLength: 0)
                HStack(spacing: 7 * scale) {
                    Button(action: finish) { label("Beenden", "xmark", scale) }
                        .buttonStyle(WatchButtonStyle(foreground: Theme.end, background: Theme.surface, height: 80 * scale, fontSize: 15 * scale))
                    Button {
                        runner.togglePause()
                        withAnimation { page = .live }
                    } label: {
                        label(runner.isPaused ? "Weiter" : "Pause", runner.isPaused ? "play.fill" : "pause.fill", scale)
                    }
                    .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.accent, height: 80 * scale, fontSize: 15 * scale))
                }
            }
        }
    }

    private func label(_ text: String, _ symbol: String, _ scale: CGFloat) -> some View {
        VStack(spacing: 6 * scale) {
            Image(systemName: symbol).font(.system(size: 20 * scale, weight: .bold))
            Text(text)
        }
    }
}
