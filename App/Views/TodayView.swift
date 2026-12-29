import SwiftUI

struct TodayView: View {
    enum Sheet: String, Identifiable {
        case settings, belt, news, setup
        var id: String { rawValue }
    }

    @Binding var sheet: Sheet?
    var news: [Release]
    var finishSetup: (BodyData) -> Void
    var openDemo: () -> Void
    /// A real walk on a treadmill that is not connected.
    var openManual: () -> Void
    var openWalk: () -> Void
    @Environment(WalkStore.self) private var store
    @Environment(BeltScanner.self) private var belt
    @Environment(DayStepsReader.self) private var daySteps

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                treadmill
                week
                recent
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .readableWidth()
        }
        .background(.black)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .settings: SettingsView { self.sheet = .belt }
            case .belt: BeltView(scanner: belt)
            case .news: NewsView(releases: news)
            case .setup: SetupView(suggestion: store.body, finish: finishSetup)
            }
        }
    }

    private var treadmill: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Laufband").font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 12) {
                beltButton
                manualButton
                if store.showsDemo { demoButton }
            }
        }
    }

    private var beltButton: some View {
        Button(action: tapBelt) {
            HStack(spacing: 14) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(belt.savedName ?? "Laufband verbinden").font(.system(size: 17, weight: .bold))
                    Text(beltStatus).font(.system(size: 15)).foregroundStyle(belt.isReady ? Theme.accent : Theme.label)
                }
                Spacer(minLength: 0)
                if isConnecting {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.label).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 72)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var isConnecting: Bool {
        belt.savedName != nil && belt.bluetooth != .poweredOff && [.waiting, .connecting, .reading].contains(belt.phase)
    }

    private var beltStatus: String {
        if belt.isReady { return "Verbunden, Training öffnen" }
        if belt.savedName == nil { return "Einmal suchen, danach merkt sich PadBuddy das Band" }
        if belt.bluetooth == .poweredOff { return "Bluetooth ist aus" }
        if belt.bluetooth == .unauthorized { return "Bluetooth ist nicht erlaubt" }
        if belt.phase == .waiting { return "Wird gesucht, schalte das Band ein" }
        return isConnecting || belt.phase == .connected ? "Verbinde …" : "Nicht verbunden, tippe zum Verbinden"
    }

    private func tapBelt() {
        if belt.isReady {
            openWalk()
        } else if belt.savedName != nil, belt.phase == .idle || belt.isEnded {
            belt.reconnect(byTap: true)
        } else {
            sheet = .belt
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Logo(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("PadBuddy").font(.system(size: 30, weight: .heavy)).accessibilityAddTraits(.isHeader)
                    if store.showsDemoWalks { DemoBadge() }
                }
                Text("Your Walking Pad Companion").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.label)
            }
            Spacer(minLength: 0)
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.surface, in: Circle())
            }
            .accessibilityLabel("Einstellungen")
        }
    }

    /// For every treadmill that PadBuddy cannot control.
    private var manualButton: some View {
        Button(action: openManual) {
            HStack(spacing: 14) {
                Image(systemName: "speedometer")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ohne Verbindung trainieren").font(.system(size: 17, weight: .bold))
                    Text("Tempo selbst einstellen, mit jedem Laufband").font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.label).accessibilityHidden(true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 72)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Opens the same training screen, only with a simulated treadmill.
    private var demoButton: some View {
        Button(action: openDemo) {
            HStack(spacing: 14) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Demo-Laufband").font(.system(size: 17, weight: .bold))
                        DemoBadge()
                    }
                    Text("Alles simuliert, nur zum Ausprobieren").font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.label).accessibilityHidden(true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 72)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var week: some View {
        let days = store.week()
        let highest = max(days.map(\.steps).max() ?? 0, 1)
        return VStack(spacing: 14) {
            HStack {
                Text("Diese Woche").font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                HStack(spacing: 6) {
                    WalkIcon.steps.view(size: 18)
                    Text(Format.whole(days.reduce(0) { $0 + $1.steps })).numberStyle(20)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days) { day in
                    VStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: day.steps > 0 ? 10 : 2)
                            .fill(day.steps > 0 ? (day.isToday ? Theme.accent : Theme.accentDim) : Theme.surfaceHigh)
                            .frame(height: max(4, 100 * day.steps / highest))
                        Text(day.name)
                            .font(.system(size: 14, weight: day.isToday ? .bold : .regular))
                            .foregroundStyle(day.isToday ? .white : Theme.label)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.name): \(Format.whole(day.steps)) Schritte")
                }
            }
            .frame(height: 128, alignment: .bottom)
            if let total = daySteps.total(store.records) {
                Text("\(DaySteps.text(total)) Schritte").font(.system(size: 14)).monospacedDigit().foregroundStyle(Theme.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var recent: some View {
        let records = store.recent()
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("Letzte Einheiten").font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                    // The list never mixes demos and real walks.
                    if store.showsDemoWalks { DemoBadge() }
                }
                VStack(spacing: 0) {
                    ForEach(records) { record in
                        if record.id != records.first?.id { Divider().padding(.leading, 20) }
                        row(record)
                    }
                }
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
            }
        }
    }

    private func row(_ record: WalkRecord) -> some View {
        NavigationLink(value: record.id) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Format.shortDay(record.start)), \(Format.time(record.start))").font(.system(size: 17, weight: .bold))
                    Text("\(Format.whole(record.minutes)) min bei \(Format.speed(record.speed)) km/h").font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    WalkIcon.steps.view(size: 18)
                    Text(Format.whole(record.steps)).numberStyle(24)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Format.whole(record.steps)) Schritte")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct BigButtonStyle: ButtonStyle {
    var foreground: Color
    var background: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 19, weight: .bold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(background, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
