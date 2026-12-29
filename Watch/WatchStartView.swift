import SwiftUI

/// Starts the treadmill, or says what is missing for that.
struct WatchStartView: View {
    var phone: PhoneLink
    @State private var asksToStart = false

    var body: some View {
        WatchScreen { scale in
            HStack(spacing: 5 * scale) {
                Logo(width: 20 * scale)
                if phone.snapshot?.isMadeUp == true {
                    DemoBadge(size: 10 * scale)
                } else {
                    Text("PadBuddy").font(.system(size: 14 * scale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        } content: { scale in
            let shown = status
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Image(systemName: shown.symbol)
                    .font(.system(size: 34 * scale, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text(shown.title).font(.system(size: 18 * scale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(phone.problem ?? phone.snapshot?.message ?? shown.text)
                    .font(.system(size: 13 * scale))
                    .foregroundStyle(Theme.label)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 3 * scale)
                Spacer(minLength: 0)
                if canStart || phone.waitingFor == .start {
                    Button { if isManual { phone.start(isManual: true) } else { asksToStart = true } } label: {
                        Label(phone.waitingFor == .start ? "Startet …" : "Starten", systemImage: "play.fill")
                    }
                    .buttonStyle(WatchButtonStyle(foreground: .black, background: Theme.accent, height: 46 * scale, fontSize: 17 * scale))
                    .disabled(phone.waitingFor != nil)
                }
            }
        }
        .startConfirmation(isPresented: $asksToStart, phone: phone)
    }

    private var isManual: Bool { phone.snapshot?.isManual == true }
    private var canStart: Bool { phone.isLive && phone.snapshot?.state == .ready && phone.snapshot?.canStart == true }

    private var status: (symbol: String, title: String, text: String) {
        guard phone.isLive, let snapshot = phone.snapshot else {
            return ("iphone", "Suche iPhone …", "Klappt es nicht, öffne PadBuddy auf dem iPhone.")
        }
        return switch snapshot.state {
        case .noBelt: ("iphone", "Kein Laufband", "Verbinde es einmal in PadBuddy auf dem iPhone.")
        case .bluetoothOff: ("iphone", "Bluetooth fehlt", "Schalte es am iPhone ein und erlaube es PadBuddy.")
        case .disconnected: ("iphone", "Nicht verbunden", "Schalte das Band ein und öffne PadBuddy auf dem iPhone.")
        case .connecting: ("antenna.radiowaves.left.and.right", "Verbinde …", "Schalte das Laufband ein.")
        case .ready, .starting, .walking, .ending, .paused: ("figure.walk", "Bereit", snapshot.isManual == true ? "Ohne Laufband-Verbindung, mit \(Format.speed(snapshot.speed)) km/h" : snapshot.beltName ?? "Laufband verbunden")
        }
    }
}

extension View {
    /// A connected treadmill never starts without this question.
    func startConfirmation(isPresented: Binding<Bool>, phone: PhoneLink) -> some View {
        let isDemo = phone.snapshot?.isMadeUp == true
        return confirmationDialog(isDemo ? "Demo-Laufband jetzt starten?" : "Laufband jetzt starten?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Band starten") { phone.start(isManual: false) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(isDemo ? "Alles ist simuliert, kein echtes Band bewegt sich." : "Es läuft mit dem niedrigsten Tempo an.")
        }
        // A question about the demo must not start the real belt.
        .onChange(of: isDemo) { isPresented.wrappedValue = false }
    }
}
