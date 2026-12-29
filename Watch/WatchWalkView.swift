import SwiftUI

/// The walk that runs on the iPhone. It opens on the page with the values. Speed, pause and stop are
/// one swipe to the right or one tap away, on the left like in Apple's Workout app.
struct WatchWalkView: View {
    var phone: PhoneLink
    var snapshot: WalkSnapshot
    /// Nil without a fresh value, always in the demo.
    var beats: Double?
    @State private var page = StartScreen.name == "control" ? Page.control : .live
    @State private var asksToStart = false
    /// The display has dimmed. Then the numbers matter most, watchOS allows no app to prevent it.
    @Environment(\.isLuminanceReduced) private var isDimmed

    private enum Page { case live, control }

    var body: some View {
        TabView(selection: $page) {
            control.tag(Page.control)
            live.tag(Page.live)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .overlay(alignment: .bottom) { pageDots.padding(.bottom, 5 * WatchScreen<EmptyView, EmptyView>.scale).opacity(isDimmed ? 0 : 1) }
        .ignoresSafeArea()
        .startConfirmation(isPresented: $asksToStart, phone: phone)
    }

    /// Shows that there is another page. The dots of the system would lie on top of the buttons.
    private var pageDots: some View {
        HStack(spacing: 4) {
            ForEach([Page.control, .live], id: \.self) { dot in
                Circle().fill(dot == page ? Color.white : Theme.label.opacity(0.5)).frame(width: 4, height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private func clock(_ scale: CGFloat) -> some View {
        HStack(spacing: 5 * scale) {
            Text(Format.clock(snapshot.seconds)).numberStyle(22 * scale)
            if snapshot.isMadeUp { DemoBadge(size: 9 * scale) }
        }
    }

    /// What is wrong, or else what the belt does if it does not simply run.
    private var notice: (text: String, isWarning: Bool)? {
        if let problem = phone.problem { return (problem, true) }
        if !phone.isLive { return (isManual ? "Keine Verbindung zum iPhone, dort zählt es weiter." : "Keine Verbindung zum iPhone. Stopp notfalls mit der Fernbedienung.", true) }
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
            VStack(spacing: 8 * scale) {
                BeltRing(progress: Lap.progress(snapshot.steps), steps: snapshot.steps, isMoving: snapshot.state == .walking && phone.isLive,
                         lineWidth: (isDimmed ? 5 : 9) * scale, numberSize: (isDimmed ? 44 : 36) * scale)
                    .frame(maxHeight: 102 * scale)
                pulse(scale)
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation { page = .control } }
            .accessibilityAction(named: "Zur Steuerung") { page = .control }
        }
    }

    private func pulse(_ scale: CGFloat) -> some View {
        HStack(spacing: 5 * scale) {
            Image(systemName: "heart.fill").font(.system(size: 14 * scale, weight: .semibold)).foregroundStyle(Theme.accent).accessibilityHidden(true)
            Text(beats.map(Format.whole) ?? "–").numberStyle((isDimmed ? 24 : 20) * scale)
            Text("Puls").font(.system(size: 12 * scale)).foregroundStyle(Theme.label)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(beats.map { "Puls \(Format.whole($0))" } ?? "Kein Puls")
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
                    pauseButton(scale)
                    stopButton(scale)
                }
            }
        }
    }

    private var isManual: Bool { snapshot.isManual == true }
    private var canChangeSpeed: Bool { snapshot.state == .walking && phone.isLive }

    /// Stops the belt and keeps the walk open, afterwards it goes on from here.
    @ViewBuilder
    private func pauseButton(_ scale: CGFloat) -> some View {
        if snapshot.state == .paused || snapshot.state == .ready {
            Button { if isManual { phone.start(isManual: true) } else { asksToStart = true } } label: {
                actionLabel(phone.waitingFor == .start ? "Startet …" : "Weiter", symbol: "play.fill", scale: scale)
            }
            .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.accent, height: 60 * scale, fontSize: 15 * scale))
            .disabled(!canGoOn)
            .opacity(canGoOn ? 1 : 0.4)
        } else {
            Button { phone.pauseWalk() } label: {
                actionLabel(phone.waitingFor == .stop ? "Pausiert …" : "Pause", symbol: "pause.fill", scale: scale)
            }
            .buttonStyle(WatchButtonStyle(foreground: .white, background: Theme.surface, height: 60 * scale, fontSize: 15 * scale))
        }
    }

    /// Stops the belt and saves the walk. Never disabled, also without an answer from the iPhone.
    private func stopButton(_ scale: CGFloat) -> some View {
        // Without the belt the iPhone can only close the walk, "Stopp" would promise too much.
        let title = phone.waitingFor == .end || snapshot.state == .ending ? "Stoppt …" : snapshot.hasBelt ? "Stopp" : "Beenden"
        return Button { phone.end() } label: { actionLabel(title, symbol: snapshot.hasBelt ? "stop.fill" : "xmark", scale: scale) }
            .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.end, height: 60 * scale, fontSize: 15 * scale))
    }

    private func actionLabel(_ title: String, symbol: String, scale: CGFloat) -> some View {
        VStack(spacing: 3 * scale) {
            Image(systemName: symbol).font(.system(size: 18 * scale, weight: .bold)).accessibilityHidden(true)
            Text(title).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private var canGoOn: Bool { phone.isLive && snapshot.canStart && phone.waitingFor == nil }
}
