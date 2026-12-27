import SwiftUI

/// Finds the treadmill, shows what it says over Bluetooth and starts and stops it for a test.
struct BeltView: View {
    @State private var scanner: BeltScanner
    @State private var showsUnnamed = false
    @State private var copied = false
    @State private var lastNote: String?
    @State private var asksToStart = false
    @State private var leaving: Leaving?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// What waits for an answer while the belt still runs.
    private enum Leaving { case disconnect, close }

    init() {
        let example = StartScreen.name.flatMap { ["belt-search": false, "belt-connected": true][$0] }
        _scanner = State(initialValue: example.map(BeltScanner.example) ?? BeltScanner())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if scanner.isExample { DemoBadge() }
                    if let problem {
                        card(problem.title, problem.text)
                        if scanner.bluetooth == .unauthorized {
                            Button("Einstellungen öffnen") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
                        }
                    }
                    // A report stays, even if Bluetooth is gone.
                    if problem == nil || scanner.report != nil { content }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(.black)
            // Outside of the scroll view, so it can always be reached.
            .safeAreaInset(edge: .bottom) { if canControl { stopButton } }
            .navigationTitle("Laufband verbinden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { leave(.close) } }
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Laufband jetzt starten?", isPresented: $asksToStart, titleVisibility: .visible) {
            Button("Band starten") { scanner.startBelt() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Band setzt sich in Bewegung. Stell Dich neben das Band oder auf die Seitenteile und halte die Fernbedienung bereit.")
        }
        .confirmationDialog("Das Band läuft noch", isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, titleVisibility: .visible, presenting: leaving) { step in
            Button("Band stoppen") { scanner.stopBelt() }
            Button("Trotzdem trennen", role: .destructive) { finish(step) }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text("Ohne Verbindung kann PadBuddy es nicht mehr stoppen.")
        }
        .interactiveDismissDisabled(scanner.report != nil)
        // iOS would stop listening when the screen locks.
        .onChange(of: isBusy, initial: true) { _, isBusy in UIApplication.shared.isIdleTimerDisabled = isBusy }
        .onDisappear {
            scanner.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private var isBusy: Bool { [.searching, .connecting, .reading, .connected].contains(scanner.phase) }

    private var canControl: Bool { scanner.phase == .connected && scanner.canControl && scanner.report?.speedRange != nil }

    private func leave(_ step: Leaving) {
        if scanner.isMoving, !scanner.isExample { leaving = step } else { finish(step) }
    }

    private func finish(_ step: Leaving) {
        switch step {
        case .disconnect: scanner.disconnect()
        case .close: dismiss()
        }
    }

    private var problem: (title: String, text: String)? {
        switch scanner.bluetooth {
        case .poweredOff: ("Bluetooth ist aus", "Schalte Bluetooth im Kontrollzentrum ein, dann geht die Suche von selbst weiter.")
        case .unauthorized: ("Bluetooth ist nicht erlaubt", "Erlaube PadBuddy den Zugriff auf Bluetooth in den iPhone-Einstellungen.")
        case .unsupported: ("Kein Bluetooth", "Dieses Gerät kann sich nicht mit einem Laufband verbinden.")
        default: nil
        }
    }

    @ViewBuilder
    private var content: some View {
        switch scanner.phase {
        case .idle:
            card("So geht’s", "1. Schalte das Laufband ein.\n2. Schließ die App des Herstellers ganz, sonst hält sie die Verbindung.\n3. Leg das iPhone nah ans Band und starte die Suche.")
            Text("Suchen und Verbinden setzt das Band nicht in Bewegung. Es startet erst, wenn Du das danach antippst und bestätigst.")
                .font(.system(size: 15)).foregroundStyle(Theme.label)
            Button { scanner.search() } label: { Label("Laufband suchen", systemImage: "magnifyingglass") }
                .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
        case .searching:
            deviceList
        case .connecting:
            waiting("Verbinde mit \(scanner.report?.name ?? "Gerät") …")
            cancelButton("Abbrechen")
        case .reading:
            waiting("Lese, was das Gerät anbietet …")
            cancelButton("Abbrechen")
        case .connected:
            if let report = scanner.report { result(report, isConnected: true) }
            Button("Trennen") { leave(.disconnect) }
                .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surface))
        case .ended(let message):
            card("Nicht mehr verbunden", message)
            if let report = scanner.report, !report.services.isEmpty { result(report, isConnected: false) }
            Button { scanner.search() } label: { Label("Neu suchen", systemImage: "magnifyingglass") }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surface))
        }
    }

    // MARK: Search

    @ViewBuilder
    private var deviceList: some View {
        let devices = scanner.sortedDevices
        let unnamed = devices.filter { $0.name == nil && !$0.looksLikeBelt }.count
        waiting("Suche läuft. Tippe auf Dein Laufband.")
        VStack(spacing: 10) {
            ForEach(devices.filter { showsUnnamed || $0.name != nil || $0.looksLikeBelt }) { device in
                Button { scanner.connect(device) } label: { row(device) }.buttonStyle(.plain)
            }
        }
        if unnamed > 0 {
            Toggle("Geräte ohne Namen zeigen (\(unnamed))", isOn: $showsUnnamed).font(.system(size: 15))
        }
        Text("Nicht dabei? Schließ die App des Herstellers, schalte das Band kurz aus und wieder ein und schau auch bei den Geräten ohne Namen.")
            .font(.system(size: 15)).foregroundStyle(Theme.label)
    }

    private func row(_ device: BeltScanner.Device) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name ?? "Ohne Namen").font(.system(size: 17, weight: .bold))
                if device.looksLikeBelt {
                    Text("Vermutlich ein Laufband").font(.system(size: 15)).foregroundStyle(Theme.accent)
                }
            }
            Spacer(minLength: 0)
            Text(["sehr schwach", "weit weg", "in der Nähe", "ganz nah"][device.signal]).font(.system(size: 14)).foregroundStyle(Theme.label)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.label).accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
        .contentShape(Rectangle())
    }

    // MARK: Result

    @ViewBuilder
    private func result(_ report: BeltReport, isConnected: Bool) -> some View {
        card(report.beltProtocol.title, report.beltProtocol.text, over: report.name)
        if let data = report.treadmillData {
            HStack {
                Metric(icon: .speed, value: data.speed.map(Format.speed) ?? "–", unit: "km/h", size: 34)
                Spacer(minLength: 4)
                Metric(icon: .distance, value: data.meters.map { Format.kilometers(Double($0) / 1000) } ?? "–", unit: "km", size: 34)
                Spacer(minLength: 4)
                Metric(icon: .duration, value: data.seconds.map { Format.clock(Double($0)) } ?? "–", unit: "Dauer", size: 34)
            }
            .padding(.horizontal, 14)
        }
        if canControl, let range = report.speedRange {
            controlCard(range)
        } else if isConnected, scanner.needsUnlock {
            unlockCard
        } else if isConnected {
            testCard
        }
        ShareLink(item: report.text) { Label("Bericht teilen", systemImage: "square.and.arrow.up") }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
        Button {
            UIPasteboard.general.string = report.text
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                copied = false
            }
        } label: {
            Label(copied ? "Kopiert" : "Bericht kopieren", systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surface))
        DisclosureGroup("Technische Details") { details(report).padding(.top, 12) }
            .font(.system(size: 17, weight: .bold))
            .tint(Theme.label)
    }

    private var unlockCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Steuerung freischalten").font(.system(size: 18, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Dein Laufband nimmt Befehle nur auf dem Weg des Herstellers an. Der ist für ein ähnliches Modell beschrieben, für Deins noch nicht erprobt. Das Band sollte beim Freischalten stehen bleiben. Stell Dich trotzdem daneben und halte die Fernbedienung bereit.")
                .font(.system(size: 15)).foregroundStyle(Theme.label)
            if let message = scanner.message {
                Text(message).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.end)
            }
            Button { scanner.unlock() } label: { Label(scanner.isWaiting ? "Warte auf Antwort …" : "Freischalten", systemImage: "lock.open") }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surfaceHigh))
                .disabled(scanner.isWaiting)
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private func controlCard(_ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Band steuern").font(.system(size: 18, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Zum Testen: starten, kurz laufen lassen, ein Tempo antippen, dann stoppen. Die Antworten des Bands stehen im Bericht.")
                .font(.system(size: 15)).foregroundStyle(Theme.label)
            if let message = scanner.message {
                Text(message).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.end)
            }
            Button { asksToStart = true } label: { Label("Band starten", systemImage: "play.fill") }
                .buttonStyle(BigButtonStyle(foreground: .white, background: Theme.surfaceHigh))
                .disabled(scanner.isMoving || scanner.isWaiting)
                .opacity(scanner.isMoving ? 0.4 : 1)
            HStack(spacing: 8) {
                ForEach([1.0, 2, 3].filter(range.contains), id: \.self) { speed in
                    let isCurrent = abs(speed - scanner.speed) < 0.05
                    Button { scanner.setSpeed(speed) } label: {
                        Text("\(Format.whole(speed)) km/h")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(isCurrent ? .black : .white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(isCurrent ? Theme.accent : Theme.surfaceHigh, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                }
            }
            .disabled(scanner.speed == 0)
            .opacity(scanner.speed == 0 ? 0.4 : 1)
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private var stopButton: some View {
        Button { scanner.stopBelt() } label: { Label("Band stoppen", systemImage: "stop.fill") }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.end))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.black)
    }

    /// Marks in the report show which bytes hold the speed, even if the protocol is unknown.
    private var testCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Was zeigt das Display?").font(.system(size: 18, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Diese Knöpfe steuern nichts, sie schreiben nur eine Notiz in den Bericht. Starte das Band mit seiner Fernbedienung, tippe an, was sein Display zeigt, und warte dann etwa 10 Sekunden.")
                .font(.system(size: 15)).foregroundStyle(Theme.label)
            HStack(spacing: 8) {
                ForEach(["Steht", "1 km/h", "2 km/h", "3 km/h"], id: \.self) { mark in
                    Button {
                        scanner.note("DISPLAY: \(mark)")
                        lastNote = mark
                    } label: {
                        Text(mark)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(mark == lastNote ? .black : .white)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(mark == lastNote ? Theme.accent : Theme.surfaceHigh, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(mark == lastNote ? .isSelected : [])
                }
            }
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private func details(_ report: BeltReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(report.services.enumerated()), id: \.offset) { _, service in
                VStack(alignment: .leading, spacing: 6) {
                    Text(BeltReport.title(service.id)).font(.system(size: 15, weight: .bold))
                    ForEach(Array(service.characteristics.enumerated()), id: \.offset) { _, item in
                        Text(BeltReport.title(item.id) + " · " + item.properties.joined(separator: ", ")).font(.system(size: 14))
                        if let value = item.value {
                            Text(BeltReport.describe(value, id: item.id)).font(.system(size: 13, design: .monospaced)).foregroundStyle(Theme.label)
                        }
                        if let error = item.error { Text(error).font(.system(size: 13)).foregroundStyle(Theme.end) }
                    }
                }
            }
        }
        .fontWeight(.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Parts

    private func card(_ title: String, _ text: String, over: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let over { Text(over).font(.system(size: 14)).foregroundStyle(Theme.label) }
            Text(title).font(.system(size: 18, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(text).font(.system(size: 17, weight: .bold))
        }
        .accessibilityElement(children: .combine)
    }

    private func cancelButton(_ title: String) -> some View {
        Button(title) { scanner.disconnect() }
            .buttonStyle(BigButtonStyle(foreground: Theme.end, background: Theme.surface))
    }
}
