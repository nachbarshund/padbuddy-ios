import SwiftUI

/// The real walk: everything here comes from the treadmill or is estimated from its speed.
struct BeltWalkView: View {
    var session: BeltSession
    /// Saves the walk, if there is one, and closes the screen.
    var finish: () -> Void
    @AppStorage("minutes") private var minutes = 45
    @State private var asksToStart = false

    private var belt: BeltScanner { session.belt }
    private var walk: BeltWalk { session.walk }
    private var isMoving: Bool { belt.isReady && belt.isMoving }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                if belt.isExample { DemoBadge() }
                HStack(spacing: 6) {
                    Circle().fill(belt.isReady ? Theme.accent : Theme.end).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(belt.isReady ? belt.savedName ?? "Laufband verbunden" : "Keine Verbindung").font(.system(size: 14)).foregroundStyle(Theme.label)
                }
                Text(Format.clock(walk.seconds)).numberStyle(52)
                Text(status).font(.system(size: 17)).monospacedDigit().foregroundStyle(Theme.label)
            }
            Spacer(minLength: 10)
            BeltRing(progress: walk.progress, steps: walk.steps, isMoving: session.isWalking, lineWidth: 18, numberSize: 84)
                .frame(minHeight: 150, maxHeight: 236)
                .frame(maxWidth: 380)
            Spacer(minLength: 10)
            HStack {
                Metric(icon: .distance, value: Format.kilometers(walk.kilometers), unit: "km", size: 34)
                Spacer(minLength: 4)
                Metric(icon: .steps, value: Format.whole(cadence), unit: "pro Minute", size: 34)
                Spacer(minLength: 4)
                Metric(icon: .calories, value: Format.whole(walk.calories), unit: "kcal aktiv", size: 34)
            }
            .padding(.horizontal, 14)
            Spacer(minLength: 10)
            if let warning {
                Text(warning).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.end)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 10)
            }
            card
            Spacer(minLength: 10)
            buttons
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.black)
        .confirmationDialog("Laufband jetzt starten?", isPresented: $asksToStart, titleVisibility: .visible) {
            Button("Band starten") { session.start() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Band setzt sich in Bewegung und beginnt mit dem niedrigsten Tempo.")
        }
        .onChange(of: isMoving) { _, isMoving in
            if session.isEnding, !isMoving { finish() }
        }
    }

    private var cadence: Double {
        session.isWalking ? WalkMath.steps(speed: belt.speed, minutes: 1, body: walk.body) : 0
    }

    private var status: String {
        if !belt.isReady { return "Verbinde neu …" }
        if session.isWalking {
            if session.isEnding { return "Band hält an …" }
            return walk.remainingSeconds > 0 ? "noch \(Format.clock(walk.remainingSeconds))" : "Ziel erreicht"
        }
        if belt.isMoving { return "Band läuft an …" }
        return walk.seconds > 0 ? "Pause" : "Bereit"
    }

    private var warning: String? {
        if !belt.isReady { return "Ohne Verbindung kann PadBuddy das Band nicht stoppen. Nimm dafür die Fernbedienung." }
        return belt.message
    }

    // MARK: Goal and speed

    private var card: some View {
        VStack(spacing: 14) {
            if isMoving || walk.seconds > 0 {
                SpeedControl(speed: session.speed, numberSize: 48, buttonSize: 56) { session.changeSpeed(by: $0) }
                chips([1, 2, 3, 4, 5].filter { belt.speedRange?.contains(Double($0)) == true }, unit: "", isSelected: { abs(Double($0) - session.speed) < 0.05 }) {
                    session.setSpeed(Double($0))
                }
            } else {
                Text("Ziel").font(.system(size: 18, weight: .bold)).accessibilityAddTraits(.isHeader)
                chips([15, 30, 45, 60], unit: " min", isSelected: { $0 == walk.goalMinutes }) {
                    minutes = $0
                    session.setGoal($0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
        .disabled(walk.seconds > 0 && !session.isWalking)
        .opacity(walk.seconds > 0 && !session.isWalking ? 0.4 : 1)
    }

    private func chips(_ values: [Int], unit: String, isSelected: @escaping (Int) -> Bool, choose: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(values, id: \.self) { value in
                Button { choose(value) } label: {
                    Text("\(value)\(unit)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(isSelected(value) ? .black : .white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected(value) ? Theme.accent : Theme.surfaceHigh, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(unit.isEmpty ? "\(value) Kilometer pro Stunde" : "\(value) Minuten")
                .accessibilityAddTraits(isSelected(value) ? .isSelected : [])
            }
        }
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: 12) {
            Button {
                if session.end() { finish() }
            } label: {
                Label(walk.seconds > 0 || isMoving ? "Beenden" : "Schließen", systemImage: "xmark")
            }
            .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surface))
            if isMoving {
                Button { session.halt() } label: { Label("Stopp", systemImage: "stop.fill") }
                    .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.end))
            } else {
                Button { asksToStart = true } label: { Label(walk.seconds > 0 ? "Weiter" : "Starten", systemImage: "play.fill") }
                    .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
                    .disabled(!belt.isReady || !belt.canStart)
                    .opacity(belt.isReady && belt.canStart ? 1 : 0.4)
            }
        }
    }
}
