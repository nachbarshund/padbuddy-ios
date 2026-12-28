import SwiftUI

@main
struct PadBuddyApp: App {
    @State private var store: WalkStore
    @State private var health: HealthExport
    @State private var belt: BeltScanner
    @State private var center: WalkCenter

    /// The watch can wake the app in the background, then there is no screen that could set anything up.
    init() {
        let store = WalkStore()
        let health = HealthExport()
        let belt = ["belt-search": false, "belt-connected": true][StartScreen.name ?? ""].map(BeltScanner.example) ?? BeltScanner()
        _store = State(initialValue: store)
        _health = State(initialValue: health)
        _belt = State(initialValue: belt)
        _center = State(initialValue: WalkCenter(store: store, belt: belt, health: health))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(belt)
                .environment(health)
                .environment(center)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// Either the running walk, real or as a demo, or the overview.
struct RootView: View {
    @Environment(WalkStore.self) private var store
    @Environment(BeltScanner.self) private var belt
    @Environment(HealthExport.self) private var health
    @Environment(WalkCenter.self) private var center
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: TodayView.Sheet?
    /// The treadmill has just connected, so the walk opens on its own once.
    @State private var opensWalk = false
    @State private var path: [UUID] = []
    @State private var shownRecord: UUID?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session {
                // A question that is still open must not pass from the demo to the real belt.
                BeltWalkView(session: session, end: center.end).id(ObjectIdentifier(session))
            } else {
                NavigationStack(path: $path) {
                    TodayView(sheet: $sheet, openDemo: openDemo, openWalk: openSession)
                        .navigationDestination(for: UUID.self) { DetailView(id: $0) }
                }
            }
        }
        .onAppear(perform: openStartScreen)
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                center.endBackgroundTime()
                belt.reconnect()
                Task { await health.update(store.records) }
            case .background:
                belt.pauseSearch()
                center.enteredBackground()
            default: break
            }
        }
        .onChange(of: belt.isReady) { _, isReady in
            opensWalk = isReady && session == nil
            openSessionIfNeeded()
        }
        .onChange(of: belt.isMoving) { openSessionIfNeeded() }
        .onChange(of: sheet) { _, sheet in
            center.isTesting = sheet == .belt
            // Whoever had the test screen open does not need to be sent on.
            if sheet == .belt, belt.isReady { opensWalk = false }
            openSessionIfNeeded()
        }
        .onChange(of: center.session == nil) { _, isOver in
            if isOver {
                if let record = center.finished, record.id != shownRecord { path = [record.id] }
                shownRecord = center.finished?.id
            } else {
                // Started on the watch while something else was open here.
                sheet = nil
                path = []
            }
        }
        .onChange(of: belt.isEnded) { _, isEnded in
            guard isEnded else { return }
            Task {
                try? await Task.sleep(for: .seconds(2))
                if scenePhase != .background { belt.reconnect() }
            }
        }
        .onChange(of: staysAwake, initial: true) { _, staysAwake in UIApplication.shared.isIdleTimerDisabled = staysAwake }
    }

    private var session: BeltSession? { center.session }
    private var staysAwake: Bool { session != nil || sheet == .belt }

    /// A running belt always gets the screen with the stop button.
    private func openSessionIfNeeded() {
        guard session == nil || session?.isDemo == true, sheet == nil, belt.isReady, !belt.isExample else { return }
        if belt.isMoving || (session == nil && opensWalk && path.isEmpty) { openSession() }
    }

    private func openSession() {
        guard session == nil || session?.isDemo == true else { return }
        opensWalk = false
        path = []
        center.open()
    }

    private func openDemo() {
        path = []
        center.openDemo()
    }

    private func openStartScreen() {
        switch StartScreen.name {
        case "live":
            guard let demo = center.openDemo().belt as? DemoBelt else { return }
            demo.startBelt()
            demo.skip(5)
            demo.setSpeed(3)
            demo.skip(1200)
        case "settings": sheet = .settings
        case "belt", "belt-search", "belt-connected": sheet = .belt
        case "detail": path = store.latest.map { [$0.id] } ?? []
        default: break
        }
    }
}
