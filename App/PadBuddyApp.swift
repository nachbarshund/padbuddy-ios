import SwiftUI

@main
struct PadBuddyApp: App {
    @State private var store = WalkStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// Either the running walk or the overview.
struct RootView: View {
    @Environment(WalkStore.self) private var store
    @State private var runner: WalkRunner?
    @State private var path: [UUID] = []

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let runner {
                LiveView(runner: runner) { finish(runner) }
            } else {
                NavigationStack(path: $path) {
                    TodayView(start: start)
                        .navigationDestination(for: UUID.self) { DetailView(id: $0) }
                }
            }
        }
        .onAppear(perform: openStartScreen)
    }

    private func start(speed: Double, minutes: Int) {
        let walk = Walk(speed: speed, goalMinutes: minutes, body: store.body)
        let runner = WalkRunner(walk: walk, pace: store.usesTimeLapse ? WalkRunner.timeLapse : 1)
        runner.start()
        path = []
        self.runner = runner
    }

    private func finish(_ runner: WalkRunner) {
        // The last tick and a tap on the end button can both arrive.
        guard self.runner === runner else { return }
        self.runner = nil
        guard let record = runner.finish() else { return }
        store.add(record)
        path = [record.id]
    }

    private func openStartScreen() {
        switch StartScreen.name {
        case "live":
            var walk = Walk(speed: 4, goalMinutes: 45, body: store.body)
            walk.advance(by: 1930)
            let runner = WalkRunner(walk: walk, pace: 1)
            runner.start()
            self.runner = runner
        case "detail": path = store.latest.map { [$0.id] } ?? []
        default: break
        }
    }
}
