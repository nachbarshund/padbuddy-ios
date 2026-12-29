import SwiftUI

@main
struct PadBuddyApp: App {
    @State private var store: WalkStore
    @State private var health: HealthExport
    @State private var belt: BeltScanner
    @State private var center: WalkCenter
    @State private var daySteps: DayStepsReader
    private let news: [Release]

    /// The watch can wake the app in the background, then there is no screen that could set anything up.
    init() {
        // First, before anything else writes to the defaults.
        news = StartScreen.name == nil ? Release.news() : Array(Release.all.prefix(5))
        let store = WalkStore()
        let health = HealthExport()
        let daySteps = DayStepsReader()
        let belt = ["belt-search": false, "belt-connected": true][StartScreen.name ?? ""].map(BeltScanner.example) ?? BeltScanner()
        _store = State(initialValue: store)
        _health = State(initialValue: health)
        _belt = State(initialValue: belt)
        _daySteps = State(initialValue: daySteps)
        _center = State(initialValue: WalkCenter(store: store, belt: belt, health: health, daySteps: daySteps))
    }

    var body: some Scene {
        WindowGroup {
            RootView(news: news)
                .environment(store)
                .environment(belt)
                .environment(health)
                .environment(center)
                .environment(daySteps)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// Either the running walk or the overview.
struct RootView: View {
    var news: [Release]
    @Environment(WalkStore.self) private var store
    @Environment(BeltScanner.self) private var belt
    @Environment(HealthExport.self) private var health
    @Environment(WalkCenter.self) private var center
    @Environment(DayStepsReader.self) private var daySteps
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: TodayView.Sheet?
    /// The treadmill has just connected, so the walk opens on its own once.
    @State private var opensWalk = false
    @State private var path: [UUID] = []
    @State private var shownRecord: UUID?
    @State private var hasShownNews = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session {
                // A question that is still open must not pass to the walk on another belt.
                BeltWalkView(session: session, end: center.end).id(ObjectIdentifier(session))
            } else {
                NavigationStack(path: $path) {
                    TodayView(sheet: $sheet, news: news, finishSetup: finishSetup, openDemo: openDemo, openManual: openManual, openWalk: openSession)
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
                showSetup()
                showNews()
                Task { await health.update(store.records) }
            case .background:
                belt.pauseSearch()
                daySteps.passOn(store.records, live: center.session?.realSegments ?? [], isUrgent: true)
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
        // A walk had covered the setup, now the overview is back.
        .onChange(of: path.isEmpty) { showSetup() }
        .onChange(of: belt.isEnded) { _, isEnded in
            guard isEnded else { return }
            Task {
                try? await Task.sleep(for: .seconds(2))
                if scenePhase != .background { belt.reconnect() }
            }
        }
        .task(id: DayStepsMoment(isActive: scenePhase == .active, isOver: session == nil, isWriting: health.isWorking)) { await followDaySteps() }
        .onChange(of: staysAwake, initial: true) { _, staysAwake in UIApplication.shared.isIdleTimerDisabled = staysAwake }
    }

    /// Whenever one of these changes, today's steps are read again.
    private struct DayStepsMoment: Equatable {
        var isActive: Bool
        var isOver: Bool
        var isWriting: Bool
    }

    /// Once a minute is enough, in between the steps of the belt keep the sum going.
    private func followDaySteps() async {
        // While PadBuddy writes to Health, the sums would not fit together.
        guard scenePhase == .active, !health.isWorking else { return }
        while !Task.isCancelled {
            await daySteps.update(store.records, live: center.session?.realSegments ?? [])
            try? await Task.sleep(for: .seconds(60))
        }
    }

    private var session: BeltSession? { center.session }
    private var staysAwake: Bool { session != nil || sheet == .belt }

    /// A running belt always gets the screen with the stop button.
    private func openSessionIfNeeded() {
        // News and setup must not cover the stop button. Closing them comes back here.
        if sheet == .news || sheet == .setup, belt.isMoving, !belt.isExample { sheet = nil }
        guard session?.givesWay != false, sheet == nil, belt.isReady, !belt.isExample else { return }
        if belt.isMoving || (session == nil && opensWalk && path.isEmpty) { openSession() }
    }

    private func openSession() {
        guard session?.givesWay != false else { return }
        opensWalk = false
        path = []
        center.open()
    }

    /// Until height and weight are entered, also for those who used an older version without ever setting them. Never during a walk.
    private func showSetup() {
        guard store.needsSetup, StartScreen.name == nil, session == nil, !belt.isMoving, sheet == nil, path.isEmpty else { return }
        sheet = .setup
    }

    private func finishSetup(_ body: BodyData) {
        store.finishSetup(body)
        sheet = nil
        // After an update the news follow, they had to wait.
        showNews()
    }

    /// Once after an update, never during a walk.
    private func showNews() {
        guard !hasShownNews, !news.isEmpty, StartScreen.name == nil, session == nil, !belt.isMoving, sheet == nil, path.isEmpty else { return }
        hasShownNews = true
        sheet = .news
        Release.markSeen()
    }

    private func openDemo() {
        path = []
        center.openDemo()
    }

    private func openManual() {
        path = []
        center.openManual()
    }

    private func openStartScreen() {
        switch StartScreen.name {
        case "live":
            guard let demo = center.openDemo().belt as? DemoBelt else { return }
            demo.startBelt()
            demo.skip(5)
            demo.setSpeed(3)
            demo.skip(1200)
        case "manual": center.openManual()
        case "settings": sheet = .settings
        case "news": sheet = .news
        case "setup": sheet = .setup
        case "belt", "belt-search", "belt-connected": sheet = .belt
        case "detail": path = store.latest.map { [$0.id] } ?? []
        default: break
        }
    }
}
