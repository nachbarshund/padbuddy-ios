import SwiftUI

/// The walk: everything here comes from the treadmill or is estimated from its speed. The demo differs only in its treadmill
/// and says so. Without a connection the user sets the speed, and no text may promise that PadBuddy moves or stops a belt.
struct BeltWalkView: View {
    var session: BeltSession
    /// Stops the belt, saves the walk, if there is one, and closes the screen.
    var end: () -> Void
    @Environment(WalkStore.self) private var store
    @Environment(DayStepsReader.self) private var daySteps
    @State private var asksToStart = false

    private var belt: any WalkBelt { session.belt }
    private var walk: BeltWalk { session.walk }
    private var isMoving: Bool { belt.isReady && belt.isMoving }

    var body: some View {
        WalkLayout(seconds: walk.seconds, steps: walk.steps, isMoving: session.isWalking, status: status, warning: warning, day: day) {
            HStack(spacing: 6) {
                if belt.isDemo { DemoBadge(size: 14) }
                if !belt.isManual { Circle().fill(belt.isReady ? Theme.accent : Theme.end).frame(width: 8, height: 8).accessibilityHidden(true) }
                Text(belt.isManual ? "Ohne Laufband-Verbindung" : belt.isReady ? belt.savedName ?? "Laufband verbunden" : "Keine Verbindung")
                    .font(.system(size: 14)).foregroundStyle(Theme.label).lineLimit(1)
            }
        } metrics: { size in
            Metric(icon: .distance, value: Format.kilometers(walk.kilometers), unit: "km", size: size)
            Spacer(minLength: 4)
            Metric(icon: .steps, value: Format.whole(cadence), unit: "pro Minute", size: size)
            Spacer(minLength: 4)
            Metric(icon: .calories, value: Format.whole(walk.calories), unit: "kcal aktiv", size: size)
        } controls: { isTight in
            // Before the start there is nothing to set, a connected belt begins with its lowest speed.
            if belt.isManual || isMoving || walk.seconds > 0 { speedCard(isTight: isTight) }
        } buttons: {
            buttons
        }
        .alert(belt.isDemo ? "Demo-Laufband jetzt starten?" : "Laufband jetzt starten?", isPresented: $asksToStart) {
            Button("Band starten") { session.start() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(belt.isDemo ? "Alles ist simuliert, kein echtes Laufband bewegt sich. Es beginnt wie ein echtes mit dem niedrigsten Tempo."
                : "Das Band setzt sich in Bewegung und beginnt mit dem niedrigsten Tempo.")
        }
        .alert("Bist Du die ganze Zeit gelaufen?", isPresented: hasGap, presenting: session.manualBelt?.gap) { _ in
            Button("Ja, mitzählen") { session.manualBelt?.answer(wasWalking: true) }
            Button("Nein, weglassen", role: .cancel) { session.manualBelt?.answer(wasWalking: false) }
        } message: { gap in
            Text("Das Training war noch offen. Von \(Format.time(gap.start)) bis \(Format.time(gap.end)) hat PadBuddy nichts von Dir gehört.")
        }
    }

    /// Only the two answers close the question.
    private var hasGap: Binding<Bool> { Binding(get: { session.manualBelt?.gap != nil }, set: { _ in }) }

    private var cadence: Double {
        session.isWalking ? WalkMath.steps(speed: belt.speed, minutes: 1, body: walk.body) : 0
    }

    /// Nothing while walking, the ring says it all.
    private var status: String? {
        if !belt.isReady { return "Verbinde neu …" }
        // The place of the buttons already says it.
        if session.isEnding, isMoving { return session.isSlowingDown ? nil : "Band hält an …" }
        if session.isWalking { return nil }
        if belt.isMoving { return "Band läuft an …" }
        return walk.seconds > 0 ? "Pause" : belt.isManual ? "Stell das Tempo Deines Laufbands ein" : "Bereit"
    }

    private var day: String? {
        if belt.isDemo { return DaySteps.ringText(DaySteps.example(walk.steps)) }
        return daySteps.total(store.records, live: session.realSegments).map(DaySteps.ringText)
    }

    private var warning: String? {
        if !belt.isReady { return "Ohne Verbindung kann PadBuddy das Band nicht stoppen. Nimm dafür die Fernbedienung." }
        return belt.message
    }

    // MARK: Speed

    private func speedCard(isTight: Bool) -> some View {
        VStack(spacing: 14) {
            SpeedControl(speed: session.speed, numberSize: isTight ? 40 : 48, buttonSize: 56) { session.changeSpeed(by: $0) }
            if !isTight { speedChips }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, isTight ? 8 : 14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
        .disabled(isSpeedFixed)
        .opacity(isSpeedFixed ? 0.4 : 1)
    }

    private var isSpeedFixed: Bool { session.isEnding || (!belt.isManual && walk.seconds > 0 && !session.isWalking) }

    private var speedChips: some View {
        HStack(spacing: 8) {
            ForEach([1, 2, 3, 4, 5].filter { belt.speedRange?.contains(Double($0)) == true }, id: \.self) { speed in
                let isSelected = abs(Double(speed) - session.speed) < 0.05
                Button { session.setSpeed(Double(speed)) } label: {
                    Text("\(speed)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(isSelected ? .black : .white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? Theme.accent : Theme.surfaceHigh, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(speed) Kilometer pro Stunde")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // MARK: Buttons

    /// While the belt runs both stop it at once: on the left the walk stays open, on the right it is saved.
    /// Before the walk the start is on the right. A second tap there only meets the question, never "Abschließen".
    /// After "Abschließen" there is nothing left to tap while the belt slows down. If it does not, the stop comes back.
    @ViewBuilder
    private var buttons: some View {
        if isMoving, session.isEnding {
            if session.isSlowingDown {
                slowingDown
            } else {
                Button(action: end) { buttonLabel("Nochmal stoppen", symbol: "stop.fill") }
                    .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.end))
                    .accessibilityHint("Hält das Band an und speichert das Training")
            }
        } else if isMoving {
            Button { session.halt() } label: { buttonLabel("Pausieren", symbol: "pause.fill") }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surfaceHigh))
                .accessibilityHint(belt.isManual ? "Hält die Zeit an, das Training bleibt offen" : "Hält das Band an, das Training bleibt offen")
            finishButton
        } else if walk.seconds > 0 {
            startButton("Weiter")
            finishButton
        } else {
            Button(action: end) { buttonLabel("Schließen", symbol: "xmark") }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surface))
            startButton("Starten")
        }
    }

    /// As high as the buttons, so that nothing moves.
    private var slowingDown: some View {
        HStack(spacing: 12) {
            ProgressView().tint(Theme.accent)
            Text("Laufband fährt herunter …")
                .font(.system(size: 19, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(Theme.surface, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Laufband fährt herunter")
    }

    private func startButton(_ title: String) -> some View {
        // Without a connection nothing starts to move, so there is nothing to confirm.
        Button { if belt.isManual { session.start() } else { asksToStart = true } } label: { buttonLabel(title, symbol: "play.fill") }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
            .disabled(!belt.isReady || !belt.canStart)
            .opacity(belt.isReady && belt.canStart ? 1 : 0.4)
    }

    private var finishButton: some View {
        Button(action: end) { buttonLabel("Abschließen", symbol: "stop.fill") }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.end))
            .accessibilityHint(isMoving && !belt.isManual ? "Hält das Band an und speichert das Training" : "Speichert das Training")
    }

    /// "Abschließen" is a tight fit beside the ring of an iPhone on its side.
    private func buttonLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 10)
    }
}
