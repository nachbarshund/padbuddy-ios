import SwiftUI

@main
struct PadBuddyWatchApp: App {
    var body: some Scene {
        WindowGroup { WatchRootView().tint(Theme.accent) }
    }
}

struct WatchRootView: View {
    @State private var runner: WalkRunner?
    @State private var finished: WalkRecord?

    var body: some View {
        ZStack {
            if let runner {
                WatchWalkView(runner: runner) { finish(runner) }
            } else if let finished {
                WatchDoneView(record: finished) { self.finished = nil }
            } else {
                WatchStartView(start: start)
            }
        }
        .onAppear(perform: openStartScreen)
    }

    private func start(speed: Double) {
        let runner = WalkRunner(walk: Walk(speed: speed, body: BodyData()))
        runner.start()
        self.runner = runner
    }

    private func finish(_ runner: WalkRunner) {
        // The last tick and a tap on the end button can both arrive.
        guard self.runner === runner else { return }
        finished = runner.finish()
        self.runner = nil
    }

    private func openStartScreen() {
        var walk = Walk(speed: 4, body: BodyData())
        switch StartScreen.name {
        case "live", "control":
            walk.advance(by: 1930)
            let runner = WalkRunner(walk: walk, pace: 1)
            runner.start()
            self.runner = runner
        case "done":
            walk.advance(by: 2700)
            finished = WalkRecord(walk, end: .now)
        default: break
        }
    }
}
