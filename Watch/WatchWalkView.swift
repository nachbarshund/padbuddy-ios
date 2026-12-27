import SwiftUI

/// The walk that runs on the iPhone. The stop button is on both pages, speed and end are one swipe or tap away.
struct WatchWalkView: View {
    var phone: PhoneLink
    var snapshot: WalkSnapshot
    @State private var page = StartScreen.name == "control" ? Page.control : .live
    @State private var asksToStart = false

    private enum Page { case live, control }

    var body: some View {
        TabView(selection: $page) {
            live.tag(Page.live)
            control.tag(Page.control)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .startConfirmation(isPresented: $asksToStart, phone: phone)
    }

    private func clock(_ scale: CGFloat) -> some View {
        HStack(spacing: 5 * scale) {
            Text(Format.clock(snapshot.seconds)).numberStyle(22 * scale)
            if snapshot.isExample { DemoBadge(size: 9 * scale) }
        }
    }

    /// What is wrong, or else what the belt does if it does not simply run.
    private var notice: (text: String, isWarning: Bool)? {
        if let problem = phone.problem { return (problem, true) }
        if !phone.isLive { return ("Keine Verbindung zum iPhone. Stopp notfalls mit der Fernbedienung.", true) }
        if !snapshot.hasBelt { return ("iPhone hat das Band verloren. Nimm die Fernbedienung.", true) }
        if let message = snapshot.message { return (message, true) }
        switch snapshot.state {
        case .starting: return ("Band läuft an …", false)
        case .ending: return ("Band hält an …", false)
        case .paused: return ("Pause", false)
        default: return nil
        }
    }

    @ViewBuilder
    private func noticeText(_ scale: CGFloat) -> some View {
        if let notice {
            Text(notice.text)
                .font(.system(size: 12 * scale, weight: .bold))
                .foregroundStyle(notice.isWarning ? Theme.end : Theme.label)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
    }

    private var live: some View {
        WatchScreen(leading: clock) { scale in
            VStack(spacing: 4 * scale) {
                VStack(spacing: 4 * scale) {
                    BeltRing(progress: Lap.progress(snapshot.steps), steps: snapshot.steps, isMoving: snapshot.state == .walking && phone.isLive,
                             lineWidth: 9 * scale, numberSize: 34 * scale)
                        .frame(maxHeight: 94 * scale)
                    if notice != nil {
                        noticeText(scale)
                    } else {
                        HStack {
                            Metric(icon: .speed, value: Format.speed(phone.speed), unit: "km/h", size: 17 * scale)
                            Spacer(minLength: 2)
                            Metric(icon: .distance, value: Format.kilometers(snapshot.kilometers), unit: "km", size: 17 * scale)
                            Spacer(minLength: 2)
                            Metric(icon: .calories, value: Format.whole(snapshot.calories), unit: "kcal", size: 17 * scale)
                        }
                        .padding(.horizontal, 4 * scale)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation { page = .control } }
                .accessibilityAction(named: "Zur Steuerung") { page = .control }
                mainButton(height: 42 * scale, fontSize: 16 * scale)
            }
        }
    }

    private var control: some View {
        WatchScreen(leading: clock) { scale in
            VStack(spacing: 6 * scale) {
                Spacer(minLength: 0)
                // No Digital Crown: a sleeve or the back of the hand must not make a real belt faster.
                SpeedControl(speed: phone.speed, numberSize: 42 * scale, buttonSize: 42 * scale, buttonColor: Theme.surface) {
                    phone.changeSpeed(by: $0)
                }
                .disabled(!canChangeSpeed)
                .opacity(canChangeSpeed ? 1 : 0.4)
                noticeText(scale)
                Spacer(minLength: 0)
                HStack(spacing: 7 * scale) {
                    Button("Beenden") { phone.end() }
                        .buttonStyle(WatchButtonStyle(foreground: Theme.end, background: Theme.surface, height: 60 * scale, fontSize: 15 * scale))
                    mainButton(height: 60 * scale, fontSize: 15 * scale)
                }
            }
        }
    }

    private var canChangeSpeed: Bool { snapshot.state == .walking && phone.isLive }

    /// Stop always works while the belt might run, also without an answer from the iPhone.
    @ViewBuilder
    private func mainButton(height: CGFloat, fontSize: CGFloat) -> some View {
        if snapshot.state == .paused || snapshot.state == .ready {
            Button { asksToStart = true } label: { Text(phone.waitingFor == .start ? "Startet …" : "Weiter") }
                .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.accent, height: height, fontSize: fontSize))
                .disabled(!canGoOn)
                .opacity(canGoOn ? 1 : 0.4)
        } else {
            Button { phone.stop() } label: { Text(phone.waitingFor == .stop ? "Stoppt …" : "Stopp") }
                .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.end, height: height, fontSize: fontSize))
        }
    }

    private var canGoOn: Bool { phone.isLive && snapshot.canStart && phone.waitingFor == nil }
}
