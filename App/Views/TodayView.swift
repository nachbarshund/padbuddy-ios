import SwiftUI

struct TodayView: View {
    enum Sheet: String, Identifiable {
        case settings, belt
        var id: String { rawValue }
    }

    @Binding var sheet: Sheet?
    var start: (Double, Int) -> Void
    var openWalk: () -> Void
    @Environment(WalkStore.self) private var store
    @Environment(BeltScanner.self) private var belt
    @AppStorage("speed") private var speed = 4.0
    @AppStorage("minutes") private var minutes = 45

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                beltButton
                startCard
                week
                if let latest = store.latest { row(latest) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(.black)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .settings: SettingsView { self.sheet = .belt }
            case .belt: BeltView(scanner: belt)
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
                    if !store.hasRealWalks { DemoBadge() }
                }
                Text("Your Walking Pad Companion").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.label)
            }
            Spacer(minLength: 0)
            Button { sheet = .settings } label: {
                Image(systemName: "person")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.surface, in: Circle())
            }
            .accessibilityLabel("Körperdaten und Einstellungen")
        }
    }

    private var startCard: some View {
        VStack(spacing: 18) {
            SpeedControl(speed: speed, numberSize: 80, buttonSize: 56) { speed = WalkMath.changed(speed, by: $0) }
            HStack(spacing: 8) {
                ForEach([15, 30, 45, 60], id: \.self) { choice in
                    Button { minutes = choice } label: {
                        Text("\(choice) min")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(choice == minutes ? .black : .white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(choice == minutes ? Theme.accent : Theme.surfaceHigh, in: Capsule())
                    }
                    .accessibilityAddTraits(choice == minutes ? .isSelected : [])
                }
            }
            Button { start(speed, minutes) } label: {
                Label("Demo-Training starten", systemImage: "play")
            }
            .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
            HStack(spacing: 18) {
                estimate(.steps, "\(Format.whole(WalkMath.steps(speed: speed, minutes: Double(minutes), body: store.body))) Schritte")
                estimate(.calories, "\(Format.whole(WalkMath.activeCalories(speed: speed, minutes: Double(minutes), body: store.body))) kcal")
            }
        }
        .buttonStyle(.plain)
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 28))
    }

    private func estimate(_ icon: WalkIcon, _ text: String) -> some View {
        HStack(spacing: 6) {
            icon.view(size: 16)
            Text("≈ \(text)").font(.system(size: 15)).foregroundStyle(Theme.label)
        }
        .accessibilityElement(children: .combine)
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
        }
    }

    private func row(_ record: WalkRecord) -> some View {
        NavigationLink(value: record.id) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Format.day(record.start)), \(Format.time(record.start))").font(.system(size: 17, weight: .bold))
                    Text("\(Format.whole(record.minutes)) min bei \(Format.speed(record.speed)) km/h").font(.system(size: 15)).foregroundStyle(Theme.label)
                }
                Spacer()
                HStack(spacing: 8) {
                    WalkIcon.steps.view(size: 20)
                    Text(Format.whole(record.steps)).numberStyle(30)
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
