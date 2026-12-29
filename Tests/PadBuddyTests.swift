import XCTest
@testable import PadBuddy

@MainActor
final class PadBuddyTests: XCTestCase {
    private let person = BodyData(heightCm: 180, weightKg: 80)

    /// The numbers of the approved design: 45 minutes at 4 km/h.
    func testEstimateMatchesTheDesign() {
        XCTAssertEqual(WalkMath.steps(speed: 4, minutes: 45, body: person).rounded(), 4167)
        XCTAssertEqual(WalkMath.activeCalories(speed: 4, minutes: 45, body: person), 120, accuracy: 0.001)
        XCTAssertEqual(WalkMath.stepLengthCm(speed: 4, body: person), 72, accuracy: 0.001)
        XCTAssertEqual(WalkMath.kilometers(speed: 4, minutes: 45), 3, accuracy: 0.001)
    }

    func testStepFactor() {
        for (speed, factor) in [(0.5, 0.30), (1, 0.30), (2, 0.335), (3, 0.37), (6.5, 0.50), (20, 0.88), (25, 0.88)] {
            XCTAssertEqual(WalkMath.stepFactor(speed: speed), factor, accuracy: 0.0001, "\(speed) km/h")
        }
    }

    func testCaloriesBetweenWalkingAndRunning() {
        // 7 km/h is half walking, half running: 0.15 ml per kg and meter.
        XCTAssertEqual(WalkMath.activeCalories(speed: 7, minutes: 60, body: person), 0.15 * 7000 * 80 * 5 / 1000, accuracy: 0.001)
        XCTAssertEqual(WalkMath.activeCalories(speed: 10, minutes: 60, body: person), 0.2 * 10000 * 80 * 5 / 1000, accuracy: 0.001)
    }

    func testSpeedStaysInRange() {
        XCTAssertEqual(WalkMath.changed(4, by: 1), 4.1)
        XCTAssertEqual(WalkMath.changed(1, by: -1), 1)
        XCTAssertEqual(WalkMath.changed(20, by: 1), 20)
    }

    func testWalkRunsUntilItIsEnded() {
        var walk = Walk(speed: 4, body: person)
        for _ in 0..<20_000 { walk.advance(by: 0.31) }
        XCTAssertEqual(walk.seconds, 6200, accuracy: 0.001)
        XCTAssertEqual(walk.steps, WalkMath.steps(speed: 4, minutes: 6200.0 / 60, body: person), accuracy: 0.1)
        XCTAssertEqual(walk.averageSpeed, 4, accuracy: 0.001)
    }

    func testOneLapIsAThousandSteps() {
        XCTAssertEqual(Lap.progress(0), 0)
        XCTAssertEqual(Lap.progress(4250), 0.25, accuracy: 0.001)
    }

    /// Three seconds of countdown, slowly up and down, and the clock starts at zero again: like the real belt.
    func testBeltSimulator() {
        var belt = BeltSimulator()
        func next() -> TreadmillData { belt.advance(by: 1, pace: 1) }
        XCTAssertEqual(next(), TreadmillData(speed: 0, seconds: 0), "Stands until it gets a start")
        belt.obey(.speed(3))
        XCTAssertEqual(next().speed, 0, "A speed is no start")
        belt.obey(.start)
        XCTAssertEqual([next(), next(), next()].map(\.speed), [0, 0, 1])
        belt.obey(.speed(3))
        XCTAssertEqual([next(), next(), next(), next(), next()].map(\.speed), [1.5, 2, 2.5, 3, 3])
        belt.obey(.stop)
        let stopping = (0..<6).map { _ in next() }
        XCTAssertEqual(stopping.map(\.speed), [2.5, 2, 1.5, 1, 0.5, 0])
        XCTAssertEqual(stopping.map(\.seconds), [7, 8, 9, 10, 11, 0])

        belt.obey(.start)
        belt.obey(.stop)
        XCTAssertEqual((0..<5).map { _ in next().speed }, [0, 0, 0, 0, 0], "Stopped during the countdown")
    }

    /// The whole way of a demo: the same control and the same walk as with a real belt, but a record that says demo.
    func testDemoWalk() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        let belt = DemoBelt(now: begin)
        var walk = BeltWalk(body: person)
        belt.onData = { walk.received(seconds: $0.seconds, speed: $0.speed ?? 0, now: belt.clock) }
        XCTAssertTrue(belt.isDemo)
        XCTAssertTrue(belt.canStart)
        XCTAssertEqual(belt.speedRange, 1...6)
        belt.skip(20)
        XCTAssertFalse(belt.isMoving, "Never starts on its own")

        belt.startBelt()
        XCTAssertTrue(belt.isMoving)
        XCTAssertFalse(belt.canStart)
        belt.skip(2)
        XCTAssertEqual(walk.seconds, 0, "Countdown")
        belt.skip(1)
        XCTAssertEqual(belt.speed, 1)
        belt.setSpeed(9)
        belt.skip(60)
        XCTAssertEqual(belt.speed, 1, "Outside of its range")
        belt.setSpeed(3)
        belt.skip(60)
        XCTAssertEqual(belt.speed, 3)
        XCTAssertEqual(walk.seconds, 121)
        let steps = walk.steps
        belt.skip(1)
        XCTAssertGreaterThan(walk.steps, steps)

        belt.stopBelt()
        belt.skip(6)
        XCTAssertFalse(belt.isMoving)
        XCTAssertTrue(belt.canStart)
        XCTAssertNil(belt.message)

        let end = begin.addingTimeInterval(5000)
        let record = try XCTUnwrap(walk.demoSummary(end: end))
        XCTAssertFalse(record.isReal)
        XCTAssertNil(HealthPlan(record), "Never in Health")
        XCTAssertEqual(record.end, end)
        XCTAssertEqual(record.steps, walk.steps)
    }

    /// While the belt slows down there is no button, so a stop that does not work has to be noticed soon.
    func testSlowDownNoticesABeltThatKeepsRunning() {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        var ignored = SlowDown(speed: 3, now: begin)
        XCTAssertTrue(ignored.isWorking(speed: 3, now: after(4.5)), "The stop may need a second try")
        XCTAssertFalse(ignored.isWorking(speed: 3, now: after(5)))
        XCTAssertTrue(ignored.isWorking(speed: 2.5, now: after(6)), "Slows down after all")
        XCTAssertFalse(ignored.isWorking(speed: 2.5, now: after(11)), "Stuck halfway")
        XCTAssertFalse(ignored.isWorking(speed: 4, now: after(12)), "Faster is no progress")

        // From the fastest speed, second by second like the real one.
        let belt = DemoBelt()
        belt.startBelt()
        belt.skip(3)
        belt.setSpeed(6)
        belt.skip(20)
        XCTAssertEqual(belt.speed, 6)
        belt.stopBelt()
        var slowDown = SlowDown(speed: belt.speed, now: begin)
        var second = 0.0
        while belt.isMoving, second < 60 {
            second += 1
            belt.skip(1)
            XCTAssertTrue(slowDown.isWorking(speed: belt.speed, now: after(second)), "\(second)")
        }
        XCTAssertEqual(second, 12)
    }

    func testDemoStopDuringTheCountdown() {
        let belt = DemoBelt()
        belt.startBelt()
        belt.skip(1)
        belt.stopBelt()
        belt.skip(10)
        XCTAssertFalse(belt.isMoving)
        XCTAssertTrue(belt.canStart, "Ready for the next start")
    }

    func testDemoTimeLapseAndBackground() {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        let belt = DemoBelt(pace: DemoBelt.timeLapse, now: begin)
        var walk = BeltWalk(body: person)
        belt.onData = { walk.received(seconds: $0.seconds, speed: $0.speed ?? 0, now: belt.clock) }
        belt.startBelt()
        for quarter in 1...12 { belt.tick(now: after(Double(quarter) / 4)) }
        XCTAssertEqual(belt.speed, 1, "The countdown still takes three seconds")
        for quarter in 13...52 { belt.tick(now: after(Double(quarter) / 4)) }
        XCTAssertEqual(walk.seconds, 615, accuracy: 0.001, "Ten minutes in ten seconds")
        // An hour in the background.
        belt.tick(now: after(3613))
        XCTAssertLessThanOrEqual(walk.seconds, 735)
        XCTAssertNil(belt.message)
    }

    /// A tap in the demo must not move the real belt, not even if the demo has just ended.
    func testWatchCommandsOfTheDemo() {
        for kind in [WatchCommand.Kind.start, .speed] {
            XCTAssertTrue(WatchCommand(kind: kind, isDemo: true).isMeant(forDemo: true))
            XCTAssertFalse(WatchCommand(kind: kind, isDemo: true).isMeant(forDemo: false))
            XCTAssertTrue(WatchCommand(kind: kind).isMeant(forDemo: false))
            XCTAssertFalse(WatchCommand(kind: kind).isMeant(forDemo: true))
        }
        for kind in [WatchCommand.Kind.refresh, .stop, .end] {
            XCTAssertTrue(WatchCommand(kind: kind, isDemo: true).isMeant(forDemo: false))
            XCTAssertTrue(WatchCommand(kind: kind).isMeant(forDemo: true))
        }
    }

    /// Without a connection the clock of the iPhone counts, also while the app sleeps.
    func testManualWalk() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        let belt = ManualBelt(speed: 3, now: begin)
        var walk = BeltWalk(body: person)
        belt.onData = { walk.received(seconds: $0.seconds, speed: $0.speed ?? 0, now: belt.clock) }
        XCTAssertTrue(belt.isManual)
        XCTAssertFalse(belt.isDemo)
        belt.tick(now: after(50))
        XCTAssertFalse(belt.isMoving, "Never starts on its own")
        belt.setSpeed(4, now: after(60))
        belt.start(now: after(100))
        XCTAssertTrue(belt.isMoving)
        for second in 1...60 { belt.tick(now: after(100 + Double(second))) }
        XCTAssertEqual(walk.seconds, 60, accuracy: 0.001)
        XCTAssertEqual(walk.steps, WalkMath.steps(speed: 4, minutes: 1, body: person), accuracy: 0.001)

        // Half an hour with a locked iPhone, then faster.
        belt.setSpeed(5, now: after(1960))
        XCTAssertEqual(walk.seconds, 1860, accuracy: 0.001)
        belt.setSpeed(99, now: after(1960))
        XCTAssertEqual(belt.speed, 5, "Outside of the range")
        belt.stop(now: after(2020))
        let steps = WalkMath.steps(speed: 4, minutes: 31, body: person) + WalkMath.steps(speed: 5, minutes: 1, body: person)
        XCTAssertEqual(walk.steps, steps, accuracy: 0.001)
        XCTAssertFalse(walk.isCounting)

        belt.tick(now: after(2300))
        belt.start(now: after(2320))
        belt.stop(now: after(2380))
        XCTAssertEqual(walk.seconds, 1980, accuracy: 0.001, "The pause does not count")

        var record = try XCTUnwrap(walk.record)
        record.source = .manual
        XCTAssertTrue(record.isReal)
        let plan = try XCTUnwrap(HealthPlan(record))
        XCTAssertEqual(plan.start, after(100))
        XCTAssertEqual(plan.end, after(2380))
        XCTAssertEqual(plan.pauses, [DateInterval(start: after(2020), end: after(2320))])
        XCTAssertEqual(try JSONDecoder().decode(WalkRecord.self, from: JSONEncoder().encode(record)), record)
    }

    func testManualWalkGoesOnAfterTheAppWasClosed() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        let first = ManualBelt(speed: 3, now: begin)
        var walk = BeltWalk(body: person)
        first.onData = { walk.received(seconds: $0.seconds, speed: $0.speed ?? 0, now: first.clock) }
        first.start(now: begin)
        first.tick(now: after(10.5))
        let kept = try JSONDecoder().decode(ManualWalk.self, from: JSONEncoder().encode(ManualWalk(belt: first.state, walk: walk)))
        XCTAssertEqual(kept, ManualWalk(belt: first.state, walk: walk))

        let second = ManualBelt(kept.belt)
        walk = kept.walk
        second.onData = { walk.received(seconds: $0.seconds, speed: $0.speed ?? 0, now: second.clock) }
        XCTAssertTrue(second.isMoving)
        second.tick(now: after(1200))
        XCTAssertEqual(walk.seconds, 1200, accuracy: 0.001)
        XCTAssertEqual(walk.kilometers, 1, accuracy: 0.001)
    }

    /// A forgotten walk must not fill Health with hours nobody has walked.
    func testManualWalkAsksAfterALongTime() {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        func forgotten(_ act: (ManualBelt) -> Void) -> (belt: ManualBelt, seconds: Double) {
            let belt = ManualBelt(speed: 3, now: begin)
            var walk = BeltWalk(body: person)
            belt.onData = { [unowned belt] in walk.received(seconds: $0.seconds, speed: $0.speed ?? 0, now: belt.clock) }
            belt.start(now: begin)
            belt.tick(now: after(600))
            belt.tick(now: after(36_000))
            XCTAssertEqual(belt.gap, ManualBelt.Gap(start: after(600), end: after(36_000), goesOn: true))
            XCTAssertFalse(belt.isMoving)
            XCTAssertEqual(walk.seconds, 600, accuracy: 0.001)
            act(belt)
            XCTAssertNil(belt.gap)
            return (belt, walk.seconds)
        }
        let no = forgotten { $0.answer(wasWalking: false, now: after(36_005)) }
        XCTAssertEqual(no.seconds, 600, accuracy: 0.001)
        XCTAssertFalse(no.belt.isMoving)
        let yes = forgotten { $0.answer(wasWalking: true, now: after(36_005)) }
        XCTAssertEqual(yes.seconds, 36_005, accuracy: 0.001)
        XCTAssertTrue(yes.belt.isMoving)
        let paused = forgotten {
            $0.stop(now: after(36_002))
            $0.answer(wasWalking: true, now: after(36_005))
        }
        XCTAssertEqual(paused.seconds, 36_000, accuracy: 0.001)
        XCTAssertFalse(paused.belt.isMoving)
        let again = forgotten {
            $0.start(now: after(36_010))
            $0.tick(now: after(36_020))
        }
        XCTAssertEqual(again.seconds, 610, accuracy: 0.001)
    }

    /// Without a connection the watch starts without a question, so that tap must never reach a connected belt.
    func testWatchCommandsWithoutAConnection() {
        for kind in [WatchCommand.Kind.start, .speed] {
            XCTAssertTrue(WatchCommand(kind: kind, isManual: true).isMeant(forDemo: false, manual: true))
            XCTAssertFalse(WatchCommand(kind: kind, isManual: true).isMeant(forDemo: false))
            XCTAssertFalse(WatchCommand(kind: kind, isManual: true).isMeant(forDemo: true))
            XCTAssertFalse(WatchCommand(kind: kind).isMeant(forDemo: false, manual: true))
        }
        for kind in [WatchCommand.Kind.stop, .end] { XCTAssertTrue(WatchCommand(kind: kind, isManual: true).isMeant(forDemo: false)) }
    }

    func testStoreKeepsAndResets() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = WalkStore(defaults: defaults)
        let examples = store.records.count
        XCTAssertGreaterThan(examples, 0)

        var walk = Walk(speed: 4, body: person)
        walk.advance(by: 2700)
        let record = WalkRecord(walk, end: .now)
        store.add(record)
        XCTAssertEqual(store.latest?.id, record.id)

        let reopened = WalkStore(defaults: defaults)
        XCTAssertEqual(reopened.record(record.id), record)

        reopened.resetExamples()
        XCTAssertEqual(reopened.records.count, examples)
        XCTAssertNil(reopened.record(record.id))
    }

    func testSetupAsksOnce() throws {
        let name = "PadBuddyTests.setup"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        let store = WalkStore(defaults: defaults)
        XCTAssertTrue(store.needsSetup)
        let suggested = try XCTUnwrap(store.latest).steps
        // Leaving the app without an answer asks again.
        XCTAssertTrue(WalkStore(defaults: defaults).needsSetup)

        store.finishSetup(BodyData(heightCm: 160, weightKg: 60))
        XCTAssertFalse(store.needsSetup)
        XCTAssertGreaterThan(try XCTUnwrap(store.latest).steps, suggested)
        XCTAssertNil(defaults.object(forKey: "records"))
        let reopened = WalkStore(defaults: defaults)
        XCTAssertFalse(reopened.needsSetup)
        XCTAssertEqual(reopened.body, BodyData(heightCm: 160, weightKg: 60))
    }

    func testSetupKeepsWhatIsThere() throws {
        let name = "PadBuddyTests.setupUpdate"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        // An older version, height and weight never set.
        let old = WalkStore(defaults: defaults)
        old.add(WalkRecord(start: .now, seconds: 600, speed: 3, steps: 900, kilometers: 0.5, calories: 30, source: .belt))
        let updated = WalkStore(defaults: defaults)
        XCTAssertTrue(updated.needsSetup)
        let records = updated.records
        // The suggested values are right.
        updated.finishSetup(updated.body)
        XCTAssertEqual(updated.records, records)
        XCTAssertFalse(WalkStore(defaults: defaults).needsSetup)

        // Changed in the settings of an older version: no question.
        defaults.removeObject(forKey: "body")
        WalkStore(defaults: defaults).body.heightCm = 172
        let set = WalkStore(defaults: defaults)
        XCTAssertFalse(set.needsSetup)
        XCTAssertEqual(set.body.heightCm, 172)
    }

    func testRealWalksReplaceTheExamples() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = WalkStore(defaults: defaults)
        XCTAssertFalse(store.hasRealWalks)
        let old = Date.now.addingTimeInterval(-30 * 86_400)
        let real = WalkRecord(start: old, seconds: 60, speed: 3, steps: 75, kilometers: 0.05, calories: 2, source: .belt,
                              segments: [WalkSegment(start: old, end: old.addingTimeInterval(90), speed: 3, steps: 75, kilometers: 0.05, calories: 2)])
        store.add(real)
        XCTAssertEqual(store.latest, real, "Newer examples no longer count")
        XCTAssertEqual(store.recent(), [real])
        let newer = (1...6).map { WalkRecord(start: old.addingTimeInterval(Double($0) * 3600), seconds: 60, speed: 3, steps: 75, kilometers: 0.05, calories: 2, source: .belt) }
        newer.forEach(store.add)
        XCTAssertEqual(store.recent(), Array(newer.reversed().prefix(5)), "The last five, newest first")
        store.resetExamples()
        let reopened = WalkStore(defaults: defaults)
        XCTAssertEqual(reopened.record(real.id), real)
        XCTAssertEqual(real.end, old.addingTimeInterval(90))
    }

    func testDeletedWalkIsGoneForGood() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = WalkStore(defaults: defaults)
        let walks = (0..<2).map { WalkRecord(start: .now.addingTimeInterval(Double($0) * -3600), seconds: 60, speed: 3, steps: 75, kilometers: 0.05, calories: 2, source: .belt) }
        walks.forEach(store.add)
        store.delete(walks[0].id)
        store.delete(UUID())
        XCTAssertEqual(store.recent(), [walks[1]], "Only the one walk is gone")
        XCTAssertEqual(WalkStore(defaults: defaults).recent(), [walks[1]])

        // Even with nothing left the examples do not come back on their own.
        store.records.forEach { store.delete($0.id) }
        XCTAssertTrue(WalkStore(defaults: defaults).records.isEmpty)
    }

    /// Decides whether deleting a walk asks about Apple Health if Health itself gives no answer.
    func testWhatPadBuddyHasWrittenToHealth() {
        var steps = HealthSteps.Report(calculated: 100, counted: 40, added: 60, total: 100)
        for state in [HealthExport.State.saved, .kept, .doubled("Watch")] {
            XCTAssertTrue(HealthExport.hasWritten(state, steps: nil))
        }
        for state in [HealthExport.State.waiting, .covered("Watch"), .skipped] {
            XCTAssertFalse(HealthExport.hasWritten(state, steps: nil))
            XCTAssertTrue(HealthExport.hasWritten(state, steps: steps), "The steps are PadBuddy's even if the workout is not")
        }
        XCTAssertFalse(HealthExport.hasWritten(nil, steps: nil))
        steps.added = 0
        XCTAssertFalse(HealthExport.hasWritten(.covered("Watch"), steps: steps))
    }

    func testHiddenDemoLeavesOnlyRealWalks() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = WalkStore(defaults: defaults)
        XCTAssertTrue(store.showsDemoWalks, "The demo is on until it is switched off")
        store.showsDemo = false
        XCTAssertFalse(store.showsDemoWalks)
        XCTAssertTrue(store.recent().isEmpty)
        XCTAssertEqual(store.week().reduce(0) { $0 + $1.steps }, 0)

        let reopened = WalkStore(defaults: defaults)
        XCTAssertFalse(reopened.showsDemo)
        reopened.showsDemo = true
        XCTAssertFalse(reopened.recent().isEmpty, "Hiding deletes nothing")
        reopened.showsDemo = false
        let real = WalkRecord(start: .now, seconds: 60, speed: 3, steps: 75, kilometers: 0.05, calories: 2, source: .belt)
        reopened.add(real)
        XCTAssertEqual(reopened.recent(), [real])
    }

    func testWeekStartsOnMonday() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let sunday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 20)))
        let store = WalkStore(defaults: defaults, now: sunday)
        let week = store.week(of: sunday, calendar: calendar)
        XCTAssertEqual(week.map(\.name), ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"])
        XCTAssertEqual(week.map(\.isToday), [false, false, false, false, false, false, true])
    }

    func testTreadmillData() throws {
        // Speed, distance and elapsed time.
        let plain = try XCTUnwrap(TreadmillData(Data([0x04, 0x04, 0x2C, 0x01, 0x7D, 0x00, 0x01, 0x96, 0x00])))
        XCTAssertEqual(plain.speed, 3)
        XCTAssertEqual(plain.meters, 65_661)
        XCTAssertEqual(plain.seconds, 150)
        // Average speed, distance, incline, energy, pulse and time.
        let full = try XCTUnwrap(TreadmillData(Data([0x8E, 0x05, 0x90, 0x01, 1, 1, 10, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 2, 99, 60, 0])))
        XCTAssertEqual(full.speed, 4)
        XCTAssertEqual(full.meters, 10)
        XCTAssertEqual(full.seconds, 60)
        // Bit 0 set: no speed in this message.
        let more = try XCTUnwrap(TreadmillData(Data([0x05, 0x00, 10, 0, 0])))
        XCTAssertNil(more.speed)
        XCTAssertEqual(more.meters, 10)
        XCTAssertNil(TreadmillData(Data([0x00])))
        XCTAssertNil(TreadmillData(Data([0x00, 0x00, 0x2C])))
        XCTAssertNil(TreadmillData(Data([0x04, 0x00, 0x2C, 0x01, 0x7D])))
    }

    func testBeltProtocol() {
        XCTAssertEqual(BeltProtocol(services: ["1826": ["2ACD", "2AD9"], "FE00": ["FE01", "FE02"]]), .ftms(hasSpeed: true, hasControl: true))
        XCTAssertEqual(BeltProtocol(services: ["FE00": ["FE01", "FE02"]]), .kingSmith)
        XCTAssertEqual(BeltProtocol(services: ["FFF0": ["FFF1", "FFF2"]]), .fitShow)
        XCTAssertEqual(BeltProtocol(services: ["180A": ["2A29"]]), .unknown)
        XCTAssertEqual(BeltProtocol.shortID("0000fe00-0000-1000-8000-00805f9b34fb"), "FE00")
        XCTAssertEqual(BeltProtocol.shortID("6E400001-B5A3-F393-E0A9-E50E24DCCA9E"), "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
        XCTAssertTrue(BeltProtocol.looksLikeBelt(name: "KS-HD-Z1D", services: []))
        XCTAssertTrue(BeltProtocol.looksLikeBelt(name: nil, services: ["1826"]))
        XCTAssertFalse(BeltProtocol.looksLikeBelt(name: "Kopfhörer", services: ["180F"]))
    }

    func testStartAsksForControlAndKeepsTheLowestSpeed() {
        var control = BeltControl()
        XCTAssertNil(control.setSpeed(2), "No speed while the belt stands")
        XCTAssertEqual(control.start(lowest: 1), .request)
        XCTAssertFalse(control.isMoving)
        XCTAssertEqual(control.answer(Data([0x80, 0x00, 0x01])), .start)
        XCTAssertTrue(control.isMoving)
        XCTAssertNil(control.start(lowest: 1))
        XCTAssertNil(control.received(speed: 0), "The countdown before the belt moves")
        XCTAssertTrue(control.isMoving)
        XCTAssertNil(control.answer(Data([0x80, 0x07, 0x01])))
        XCTAssertNil(control.received(speed: 1))
        XCTAssertEqual(control.received(speed: 1.5), .speed(1))
        XCTAssertNil(control.received(speed: 1.8), "Only once")
        XCTAssertNil(control.setSpeed(3), "Waits for the answer")
        XCTAssertEqual(control.answer(Data([0x80, 0x02, 0x01])), .speed(3))
        XCTAssertNil(control.answer(Data([0x80, 0x02, 0x01])))
        XCTAssertNil(control.received(speed: 0))
        XCTAssertFalse(control.isMoving, "Stopped with the remote")
    }

    func testStopGoesFirst() {
        var control = BeltControl()
        _ = control.start(lowest: 1)
        XCTAssertEqual(control.stop(), .stop)
        XCTAssertNil(control.answer(Data([0x80, 0x00, 0x01])), "The late answer must not release the start")
        XCTAssertEqual(control.answer(Data([0x80, 0x08, 0x05])), .request)
        XCTAssertEqual(control.answer(Data([0x80, 0x00, 0x04])), .stop, "Tried again even without control")
        XCTAssertNil(control.answer(Data([0x80, 0x08, 0x01])))
        XCTAssertFalse(control.isMoving)
        XCTAssertNil(control.message)

        _ = control.received(speed: 1)
        XCTAssertTrue(control.isMoving)
        control.fellSilent()
        XCTAssertFalse(control.isMoving, "The last value before the stop was not zero")
    }

    func testMissingAnswers() {
        var control = BeltControl()
        _ = control.start(lowest: 1)
        XCTAssertNil(control.timeout(), "No start without control")
        XCTAssertFalse(control.isMoving)
        XCTAssertNotNil(control.message)
        XCTAssertEqual(control.stop(), .stop)
        XCTAssertEqual(control.timeout(), .stop)
        XCTAssertEqual(control.timeout(), .stop)
        XCTAssertNil(control.timeout())
        XCTAssertTrue(control.message?.contains("Fernbedienung") == true)

        _ = control.start(lowest: 1)
        _ = control.answer(Data([0x80, 0x00, 0x01]))
        XCTAssertNil(control.answer(Data([0x80, 0x07, 0x04])))
        XCTAssertFalse(control.isMoving, "The belt refused to start")
    }

    /// The frames as documented for the LJJ P6.
    func testLJJBytes() {
        XCTAssertEqual(LJJControl.Command.hello.data, Data([0x88]))
        XCTAssertEqual(LJJControl.Command.start.data, Data([0xFA, 0xEF, 0x11, 0, 0, 0, 0, 0xF3, 0x04]))
        XCTAssertEqual(LJJControl.Command.stop.data, Data([0xFA, 0xEF, 0x11, 0, 0, 0, 0, 0xF4, 0x05]))
        XCTAssertEqual(LJJControl.Command.speed(3).data, Data([0xFA, 0xEF, 0x11, 0, 0, 0, 30, 0x11, 64]))
    }

    private func unlocked() -> LJJControl {
        var control = LJJControl()
        XCTAssertEqual(control.unlock(), .hello)
        XCTAssertEqual(control.timeout(), .ready)
        control.received(Data([0xFA, 0xEF, 0x91, 0, 0, 0, 0, 0x91]))
        return control
    }

    func testLJJGreeting() {
        var control = LJJControl()
        XCTAssertNil(control.start(lowest: 1), "Not before the greeting")
        _ = control.unlock()
        XCTAssertEqual(control.timeout(), .ready)
        control.received(Data([0x01, 0x02, 0x03]))
        XCTAssertEqual(control.phase, .unlocking, "Something else is no answer")
        XCTAssertNil(control.timeout())
        XCTAssertFalse(control.hasAnswered)
        XCTAssertNotNil(control.message)
        XCTAssertEqual(control.unlock(), .hello, "The greeting can be repeated")
        XCTAssertEqual(control.timeout(), .ready)
        XCTAssertNil(control.timeout())
        XCTAssertEqual(control.start(lowest: 1), .start, "Like FITIME, also without an answer")

        control = LJJControl()
        _ = control.unlock()
        control.received(Data([0xFA, 0xEF, 0x90, 0]))
        XCTAssertEqual(control.phase, .unlocking, "Only ready after both parts")
        XCTAssertEqual(control.timeout(), .ready)
        XCTAssertEqual(control.phase, .ready)
        XCTAssertFalse(control.isWaiting)
    }

    func testLJJStopWorksAtAnyTime() {
        var control = LJJControl()
        XCTAssertEqual(control.stop(), .stop)
        control = LJJControl()
        _ = control.unlock()
        XCTAssertEqual(control.stop(), .stop)
        XCTAssertNil(control.timeout(), "The greeting does not go on")
        XCTAssertFalse(control.isWaiting)
    }

    func testLJJReports() {
        XCTAssertEqual(LJJControl.speed(in: Data([0xFA, 0xEF, 0x92, 0, 0, 0, 0, 0, 0x92])), 0)
        XCTAssertEqual(LJJControl.speed(in: Data([0xFA, 0xEF, 0x92, 0, 0, 0, 10, 0, 0x9C])), 1)
        XCTAssertNil(LJJControl.speed(in: Data([0xFA, 0xEF, 0x92, 0, 0, 0, 10, 0, 0x9D])), "Wrong checksum")
        XCTAssertNil(LJJControl.speed(in: Data([0xFA, 0xEF, 0x91, 0, 0, 0, 0, 0xF3, 0x84])), "Runs, but no speed")
        XCTAssertNil(LJJControl.speed(in: Data([0xFA, 0xEF, 0x92])))
        var control = LJJControl()
        control.received(Data([0xFA, 0xEF, 0x90, 0, 0, 10, 60, 0, 0xD6]))
        XCTAssertEqual(control.speedRange, 1...6)
    }

    func testLJJStartSpeedStop() {
        var control = unlocked()
        XCTAssertNil(control.setSpeed(2), "No speed while the belt stands")
        XCTAssertEqual(control.start(lowest: 1), .start)
        XCTAssertNil(control.start(lowest: 1))
        XCTAssertNil(control.received(speed: 0))
        XCTAssertTrue(control.isMoving)
        XCTAssertEqual(control.received(speed: 2), .speed(1))
        XCTAssertNil(control.received(speed: 2))
        XCTAssertNil(control.timeout(), "It moves, nothing to do")
        XCTAssertEqual(control.setSpeed(3), .speed(3))
        XCTAssertEqual(control.stop(), .stop)
        XCTAssertNil(control.setSpeed(3), "No new speed while stopping")
        XCTAssertNil(control.received(speed: 1))
        XCTAssertNil(control.timeout(), "It already slows down")
        XCTAssertNil(control.received(speed: 0))
        XCTAssertNil(control.timeout())
        XCTAssertFalse(control.isMoving)
        XCTAssertNil(control.message)
        XCTAssertEqual(control.start(lowest: 1), .start, "Works again")
    }

    func testLJJStopThatIsIgnored() {
        var control = unlocked()
        _ = control.received(speed: 2)
        XCTAssertEqual(control.stop(), .stop, "Also stops a belt started with the remote")
        XCTAssertEqual(control.timeout(), .stop)
        XCTAssertEqual(control.timeout(), .stop)
        XCTAssertNil(control.timeout())
        XCTAssertTrue(control.message?.contains("Fernbedienung") == true)
    }

    /// From the report of the real belt: it takes six seconds to stop from 3 km/h.
    func testLJJStopWaitsWhileTheBeltSlowsDown() {
        var control = unlocked()
        _ = control.received(speed: 3)
        XCTAssertEqual(control.stop(), .stop)
        for speed in [2.1, 1.2, 0.2] {
            _ = control.received(speed: speed)
            XCTAssertNil(control.timeout(), "It already slows down")
            XCTAssertEqual(control.wait, 2)
        }
        XCTAssertEqual(control.timeout(), .stop, "Slows down no more")
        _ = control.received(speed: 0)
        XCTAssertFalse(control.isWaiting)
        XCTAssertNil(control.message)
    }

    func testBeltWalk() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        var walk = BeltWalk(body: person)
        walk.received(seconds: 0, speed: 0, now: after(0))
        walk.received(seconds: 0, speed: 1, now: after(1))
        XCTAssertFalse(walk.isCounting, "Countdown")
        for second in 1...100 { walk.received(seconds: second, speed: second <= 20 ? 1 : 3, now: after(1 + Double(second))) }
        XCTAssertTrue(walk.isCounting)
        XCTAssertEqual(walk.seconds, 100)
        XCTAssertEqual(walk.kilometers, (20.0 * 1 + 80 * 3) / 3600, accuracy: 0.0001)
        XCTAssertEqual(walk.steps, WalkMath.steps(speed: 1, minutes: 20.0 / 60, body: person) + WalkMath.steps(speed: 3, minutes: 80.0 / 60, body: person), accuracy: 0.001)
        XCTAssertEqual(walk.segments.map(\.speed), [1, 3, 3], "At most a minute each")

        // A break, then the clock of the belt starts again.
        walk.received(seconds: 0, speed: 0, now: after(102))
        XCTAssertFalse(walk.isCounting)
        walk.received(seconds: 0, speed: 1, now: after(200))
        walk.received(seconds: 1, speed: 1, now: after(201))
        XCTAssertEqual(walk.seconds, 101)
        let segment = try XCTUnwrap(walk.segments.last)
        XCTAssertEqual(segment.start, after(200))

        // Twenty seconds without a message are covered by the belt, ten minutes are not.
        walk.received(seconds: 21, speed: 1, now: after(221))
        XCTAssertEqual(walk.seconds, 121)
        walk.received(seconds: 621, speed: 1, now: after(821))
        XCTAssertEqual(walk.seconds, 121)
        walk.received(seconds: 622, speed: 1, now: after(822))
        XCTAssertEqual(walk.seconds, 122)

        let record = try XCTUnwrap(walk.record)
        XCTAssertTrue(record.isReal)
        XCTAssertEqual(record.start, after(1))
        XCTAssertEqual(record.end, after(822))
        XCTAssertEqual(record.segments?.reduce(0) { $0 + $1.kilometers } ?? 0, record.kilometers, accuracy: 0.0001)
        for (one, next) in zip(walk.segments, walk.segments.dropFirst()) { XCTAssertLessThanOrEqual(one.end, next.start) }
    }

    /// Walks saved by older versions have a pulse, which nothing shows anymore, and no source.
    func testOldRecordsStayReadable() throws {
        let old = #"{"id":"6E400001-B5A3-F393-E0A9-E50E24DCCA9E","start":0,"seconds":60,"goalMinutes":45,"speed":4,"steps":90,"kilometers":0.07,"calories":3,"pulse":99}"#
        let record = try JSONDecoder().decode(WalkRecord.self, from: Data(old.utf8))
        XCTAssertFalse(record.isReal)
        XCTAssertEqual(record.end, record.start.addingTimeInterval(60))
    }

    func testBeltWalkIsNotKeptIfVeryShort() {
        var walk = BeltWalk(body: person)
        for second in 0...10 { walk.received(seconds: second, speed: 1, now: Date(timeIntervalSinceReferenceDate: Double(second))) }
        XCTAssertEqual(walk.seconds, 10)
        XCTAssertNil(walk.record)
        XCTAssertEqual(walk.summary?.seconds, 10, "The end still shows it")
        XCTAssertNil(BeltWalk(body: person).summary)
    }

    func testLJJStopDuringTheCountdown() {
        var control = unlocked()
        _ = control.start(lowest: 1)
        XCTAssertEqual(control.stop(), .stop)
        XCTAssertNil(control.received(speed: 0))
        XCTAssertEqual(control.timeout(), .stop, "Sent again although the belt still stands")
        XCTAssertEqual(control.timeout(), .stop)
        XCTAssertNil(control.timeout())
        XCTAssertNil(control.message)
    }

    func testLJJStartThatDoesNothing() {
        var control = unlocked()
        _ = control.start(lowest: 1)
        XCTAssertEqual(control.timeout(), .stop)
        XCTAssertFalse(control.isMoving)
        XCTAssertNotNil(control.message)
    }

    func testCommandBytes() {
        XCTAssertEqual(BeltControl.Command.request.data, Data([0x00]))
        XCTAssertEqual(BeltControl.Command.start.data, Data([0x07]))
        XCTAssertEqual(BeltControl.Command.stop.data, Data([0x08, 0x01]))
        XCTAssertEqual(BeltControl.Command.speed(3).data, Data([0x02, 0x2C, 0x01]))
    }

    /// What a real treadmill (LJJ-sports) sent.
    func testRealTreadmill() throws {
        let data = try XCTUnwrap(TreadmillData(Data([0x84, 0x05] + [UInt8](repeating: 0, count: 13))))
        XCTAssertEqual(data, try XCTUnwrap(TreadmillData(Data([0x04, 0x04, 0, 0, 0, 0, 0, 0, 0]))))
        let running = try XCTUnwrap(TreadmillData(Data([0x84, 0x05, 0x64, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x0B, 0])))
        XCTAssertEqual(running.speed, 1)
        XCTAssertEqual(running.seconds, 11)
        var report = BeltReport(name: "Test", start: .now)
        report.services = [.init(id: "1826", characteristics: [.init(id: "2AD4", properties: ["lesen"])])]
        XCTAssertNil(report.speedRange)
        report.receive(Data([0x64, 0x00, 0x58, 0x02, 0x0A, 0x00]), service: "1826", characteristic: "2AD4")
        XCTAssertEqual(report.speedRange, 1...6)
    }

    func testBeltReport() {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        var report = BeltReport(name: "Test", start: begin)
        report.services = [.init(id: "1826", characteristics: [.init(id: "2ACD", properties: ["melden"])]),
                           .init(id: "180A", characteristics: [.init(id: "2A29", properties: ["lesen"])])]
        let value = Data([0x00, 0x00, 0xC8, 0x00])
        report.receive(value, service: "1826", characteristic: "2ACD", now: begin.addingTimeInterval(2))
        report.receive(value, service: "1826", characteristic: "2ACD", now: begin.addingTimeInterval(3))
        report.receive(Data("Pad".utf8), service: "180A", characteristic: "2A29", now: begin.addingTimeInterval(4))
        report.note("DISPLAY: 2 km/h", now: begin.addingTimeInterval(5))
        XCTAssertEqual(report.log.count, 3, "The same value again is not logged")
        XCTAssertEqual(report.treadmillData?.speed, 2)
        for part in ["2ACD Laufband-Werte [melden] = 00 00 C8 00 (2-mal empfangen)", "2.0  2ACD: 00 00 C8 00", "2A29: „Pad“", "5.0  DISPLAY: 2 km/h"] {
            XCTAssertTrue(report.text.contains(part), part)
        }
        for _ in 0..<BeltReport.logLimit { report.note("x", now: begin) }
        XCTAssertEqual(report.log.count, BeltReport.logLimit)
        XCTAssertEqual(report.droppedEntries, 3)
    }

    func testHealthPlan() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        func segment(_ from: Double, _ to: Double, meters: Double) -> WalkSegment {
            WalkSegment(start: after(from), end: after(to), speed: 3, steps: 10, kilometers: meters / 1000, calories: 6)
        }
        var record = WalkRecord(start: begin, seconds: 210, speed: 3, steps: 30, kilometers: 0.18, calories: 18, source: .belt,
                                segments: [segment(0, 60, meters: 50), segment(61, 151, meters: 80), segment(300, 360, meters: 50)])
        let plan = try XCTUnwrap(HealthPlan(record))
        XCTAssertEqual(plan.start, begin)
        XCTAssertEqual(plan.end, after(360))
        // The second one is longer than a minute.
        XCTAssertEqual(plan.samples.map(\.end), [after(60), after(106), after(151), after(360)])
        XCTAssertEqual(plan.samples.reduce(0) { $0 + $1.meters }, 180, accuracy: 0.001)
        XCTAssertEqual(plan.samples.reduce(0) { $0 + $1.calories }, 18, accuracy: 0.001)
        // One second is no pause.
        XCTAssertEqual(plan.pauses, [DateInterval(start: after(151), end: after(300))])

        XCTAssertTrue(plan.isCovered(from: after(-100), to: after(1000)))
        XCTAssertTrue(plan.isCovered(from: after(300), to: after(1000)))
        XCTAssertFalse(plan.isCovered(from: after(320), to: after(1000)))
        XCTAssertFalse(plan.isCovered(from: after(400), to: after(1000)))

        record.source = .demo
        XCTAssertNil(HealthPlan(record))
        record.source = .belt
        record.segments = nil
        XCTAssertNil(HealthPlan(record))
    }

    /// A message that was stuck on the way must not start the belt, a stop always counts.
    func testLateWatchCommands() {
        let sent = Date(timeIntervalSinceReferenceDate: 0)
        func isTimely(_ kind: WatchCommand.Kind, after seconds: Double) -> Bool {
            WatchCommand(kind: kind, sentAt: sent).isTimely(now: sent.addingTimeInterval(seconds))
        }
        for kind in [WatchCommand.Kind.start, .speed] {
            XCTAssertTrue(isTimely(kind, after: 2))
            XCTAssertFalse(isTimely(kind, after: 20))
            XCTAssertEqual(WatchCommand(kind: kind).attempts, 1, "Never sent twice")
        }
        for kind in [WatchCommand.Kind.stop, .end] {
            XCTAssertTrue(isTimely(kind, after: 600))
            XCTAssertGreaterThan(WatchCommand(kind: kind).attempts, 1)
        }
    }

    func testPulseOnlyDuringARealWalk() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        func action(_ change: (inout WalkSnapshot) -> Void = { _ in }) -> PulseRule.Action {
            var snapshot = WalkSnapshot(state: .walking, seconds: 60)
            snapshot.measuresPulse = true
            change(&snapshot)
            var rule = PulseRule()
            return rule.action(for: snapshot, answered: now, started: nil, now: now)
        }
        XCTAssertEqual(action(), .run)
        XCTAssertEqual(action { $0.isDemo = true }, .end, "A session leaves energy in Health")
        XCTAssertEqual(action { $0.isExample = true }, .end)
        XCTAssertEqual(action { $0.measuresPulse = false }, .end)
        XCTAssertEqual(action { $0.measuresPulse = nil }, .end)
        XCTAssertEqual(action { $0.state = .ready; $0.seconds = 0 }, .end)
    }

    func testPulseEndsWithTheWalk() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var rule = PulseRule()
        func action(_ state: WalkSnapshot.State?, after seconds: Double, answered: Double? = nil) -> PulseRule.Action {
            var snapshot = state.map { WalkSnapshot(state: $0, seconds: $0 == .ready ? 0 : 60) }
            snapshot?.measuresPulse = true
            return rule.action(for: snapshot, answered: start.addingTimeInterval(answered ?? seconds), started: start, now: start.addingTimeInterval(seconds))
        }
        // Opened by the iPhone, its state is still on the way.
        XCTAssertEqual(action(nil, after: 10, answered: -100), .run)
        XCTAssertEqual(action(.ready, after: 10, answered: -100), .run, "This is from before")
        XCTAssertEqual(action(nil, after: 60, answered: -100), .end)
        XCTAssertEqual(action(.walking, after: 70), .run)
        XCTAssertEqual(action(.paused, after: 80), .pause)
        XCTAssertEqual(action(.disconnected, after: 90), .run, "The belt probably still runs")
        XCTAssertEqual(action(.paused, after: 669), .pause)
        XCTAssertEqual(action(.paused, after: 670), .end, "Left open")
        XCTAssertEqual(action(.walking, after: 700), .run)
        XCTAssertEqual(action(.walking, after: 999, answered: 700), .run)
        XCTAssertEqual(action(.walking, after: 1000, answered: 700), .end, "The iPhone is gone")
        XCTAssertEqual(action(.walking, after: 1001), .run)
        XCTAssertEqual(action(.ready, after: 1002), .end)
    }

    func testWatchMessages() throws {
        var snapshot = WalkSnapshot(state: .walking, speed: 3, slowest: 1, fastest: 6, seconds: 60)
        let received = try XCTUnwrap(WatchMessage.unpack(WalkSnapshot.self, from: WatchMessage.pack(snapshot)))
        XCTAssertEqual(received, snapshot)
        XCTAssertNil(WatchMessage.unpack(WalkSnapshot.self, from: [:]))
        XCTAssertNil(WatchMessage.unpack(WatchCommand.self, from: WatchMessage.pack(snapshot)))

        snapshot.sentAt += 1
        XCTAssertTrue(snapshot.isSame(as: received), "Only the time is new")
        snapshot.steps = 1
        XCTAssertFalse(snapshot.isSame(as: received))
        XCTAssertFalse(snapshot.isSame(as: nil))

        XCTAssertEqual(snapshot.changed(3, by: 1), 3.1)
        XCTAssertEqual(snapshot.changed(6, by: 1), 6)
        XCTAssertEqual(snapshot.changed(1, by: -1), 1)
        snapshot.state = .disconnected
        XCTAssertTrue(snapshot.hasWalk, "The walk stays on the watch when the belt is lost")
        XCTAssertFalse(snapshot.hasBelt)
    }

    func testHealthSteps() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        func time(_ from: Double, _ to: Double) -> DateInterval { DateInterval(start: after(from), end: after(to)) }
        let segments = (0..<5).map { WalkSegment(start: after(Double($0) * 60), end: after(Double($0) * 60 + 60), speed: 4, steps: 100, kilometers: 0.07, calories: 3) }
        let record = WalkRecord(start: begin, seconds: 300, speed: 4, steps: 500, kilometers: 0.35, calories: 15, source: .belt, segments: segments)
        let plan = try XCTUnwrap(HealthPlan(record))

        // Nobody else counted.
        let all = HealthSteps(plan: plan, missing: 500, others: [])
        XCTAssertEqual(all.added, 500)
        XCTAssertEqual(all.samples.map(\.steps), [100, 100, 100, 100, 100])

        // The watch counted some, in two parts that overlap each other. Nothing goes into that time.
        let others = [time(200, 230), time(-50, 90), time(80, 100)]
        let some = HealthSteps(plan: plan, missing: 333, others: others)
        XCTAssertEqual(some.added, 333)
        XCTAssertEqual(some.samples.first?.start, after(100))
        XCTAssertEqual(some.samples.last?.end, after(300))
        XCTAssertTrue(some.samples.allSatisfy { sample in others.allSatisfy { $0.end <= sample.start || $0.start >= sample.end } })

        // Counted enough, or the whole time.
        XCTAssertEqual(HealthSteps(plan: plan, missing: 0, others: []).samples, [])
        XCTAssertEqual(HealthSteps(plan: plan, missing: -20, others: []).samples, [])
        XCTAssertEqual(HealthSteps(plan: plan, missing: 300, others: [time(0, 300)]).samples, [])
        let fine = HealthSteps.Report(calculated: 500, counted: 167, added: 333, total: 500)
        XCTAssertFalse(fine.isShort || fine.isOver)
        XCTAssertEqual(fine.gained, 333)
        let more = HealthSteps.Report(calculated: 500, counted: 620, added: 0, total: 620)
        XCTAssertFalse(more.isShort || more.isOver, "The watch counted more")
        let ignored = HealthSteps.Report(calculated: 500, counted: 167, added: 333, total: 167)
        XCTAssertTrue(ignored.isShort, "Health ignores the added ones")
        XCTAssertEqual(ignored.short, 333)
        XCTAssertEqual(ignored.gained, 0)
        let twice = HealthSteps.Report(calculated: 500, counted: 167, added: 500, total: 667)
        XCTAssertTrue(twice.isOver)
        XCTAssertTrue(fine.isBetter(than: ignored))
        XCTAssertTrue(ignored.isBetter(than: twice), "Too few are better than too many")
        XCTAssertFalse(twice.isBetter(than: ignored))
        // Saved by 0.16.0 and older.
        let old = try JSONDecoder().decode(HealthSteps.Report.self, from: Data(#"{"calculated":4086,"counted":345,"added":2137,"total":2151,"isRemoved":false}"#.utf8))
        XCTAssertNil(old.isSettled)
        XCTAssertEqual(old.short, 1935)

        // The watch counts a little all the time: no room in the gaps, so all steps are written. Never if the others have enough.
        let busy = [time(0, 300)]
        XCTAssertEqual(HealthSteps.gaps(plan: plan, calculated: 500, counted: 40, others: busy).added, 0)
        XCTAssertEqual(HealthSteps.whole(plan: plan, calculated: 500, counted: 40).added, 500)
        XCTAssertEqual(HealthSteps.whole(plan: plan, calculated: 500, counted: 500).added, 0)

        // Only 20 seconds are free, nobody makes 300 steps in them.
        XCTAssertEqual(HealthSteps(plan: plan, missing: 300, others: [time(0, 280)]).added, 60)
    }

    func testDaySteps() throws {
        let midnight = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { midnight.addingTimeInterval(seconds) }
        func minutes(_ from: Double, _ count: Int) -> [WalkSegment] {
            (0..<count).map { WalkSegment(start: after(from + Double($0) * 60), end: after(from + Double($0) * 60 + 60), speed: 4, steps: 100, kilometers: 0.07, calories: 3) }
        }
        func record(_ segments: [WalkSegment], _ source: WalkRecord.Source = .belt) -> WalkRecord {
            WalkRecord(start: segments[0].start, seconds: 300, speed: 4, steps: 500, kilometers: 0.35, calories: 15, source: source, segments: segments)
        }
        let walk = minutes(36_000, 5)
        let start = after(36_000)

        // Health was read before the walk, then the watch turns out to have counted some of it.
        XCTAssertEqual(DaySteps(midnight: midnight, health: 3000, counted: [:]).total([], live: walk), 3500)
        XCTAssertEqual(DaySteps(midnight: midnight, health: 3400, counted: [start: 400]).total([], live: walk), 3500)
        // The same after the walk was saved, and again after PadBuddy added the rest to Health.
        XCTAssertEqual(DaySteps(midnight: midnight, health: 3400, counted: [start: 400]).total([record(walk)], live: []), 3500)
        XCTAssertEqual(DaySteps(midnight: midnight, health: 3500, counted: [start: 500]).total([record(walk)], live: []), 3500)
        // The watch counted more.
        XCTAssertEqual(DaySteps(midnight: midnight, health: 3600, counted: [start: 600]).total([record(walk)], live: []), 3600)
        // An earlier walk and a running one.
        XCTAssertEqual(DaySteps(midnight: midnight, health: 3500, counted: [start: 500]).total([record(walk)], live: minutes(50_000, 2)), 3700)

        // Neither demos nor yesterday.
        let none = DaySteps(midnight: midnight, health: 3000, counted: [:])
        XCTAssertEqual(none.total([record(walk, .demo), record(minutes(-7200, 5))], live: []), 3000)
        XCTAssertEqual(none.total([], live: minutes(-120, 5)), 3300, "Only what comes after midnight")

        // Steps during a break are not from the belt.
        let part = try XCTUnwrap(DaySteps.Part(walk + minutes(36_600, 1), since: midnight))
        XCTAssertEqual(part.times, [DateInterval(start: start, end: after(36_300)), DateInterval(start: after(36_600), end: after(36_660))])
        XCTAssertEqual(DaySteps.text(4166.7), "Heute insgesamt ca. 4.167")
        XCTAssertEqual(DaySteps.ringText(4166.7), "ca. 4.167 Schritte")
    }

    func testStepsNoteForTheWidget() throws {
        let midnight = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        func after(_ seconds: Double) -> Date { midnight.addingTimeInterval(seconds) }
        let walk = [WalkSegment(start: after(36_000), end: after(36_060), speed: 4, steps: 100, kilometers: 0.07, calories: 3)]
        let part = try XCTUnwrap(DaySteps.Part(walk, since: midnight))
        let early = DaySteps(midnight: midnight, health: 3000, counted: [:], read: after(35_000))
        let late = DaySteps(midnight: midnight, health: 3040, counted: [part.start: 40], read: after(37_000))

        // Health catches up later, and the total stays the same.
        XCTAssertEqual(StepsNote(day: early, parts: [part], date: after(36_060)).steps, 3100)
        let note = StepsNote(day: late, parts: [part], date: after(37_000))
        XCTAssertEqual(note.steps, 3100)
        XCTAssertEqual(try JSONDecoder().decode(StepsNote.self, from: JSONEncoder().encode(note)), note)

        XCTAssertEqual(StepsNote.newer(early, late), late)
        XCTAssertEqual(StepsNote.newer(late, early), late)
        XCTAssertEqual(StepsNote.newer(nil, early), early)
        XCTAssertNil(StepsNote.newer(nil, nil))

        XCTAssertTrue(note.isCurrent(at: after(80_000)))
        XCTAssertFalse(note.isCurrent(at: after(100_000)), "Not yesterday's steps on a new day")
        let tomorrow = DaySteps(midnight: after(86_400), health: 10, counted: [:])
        XCTAssertEqual(tomorrow.total([part]), 10, "Nor yesterday's walk")
    }

    func testStepsPacerSparesTheUpdates() {
        var pacer = StepsPacer()
        XCTAssertTrue(pacer.isDue(100, now: start, isUrgent: false))
        XCTAssertFalse(pacer.isDue(200, now: start.addingTimeInterval(299), isUrgent: false))
        XCTAssertTrue(pacer.isDue(200, now: start.addingTimeInterval(300), isUrgent: false))
        XCTAssertTrue(pacer.isDue(210, now: start.addingTimeInterval(301), isUrgent: true), "The end of a walk")
        XCTAssertFalse(pacer.isDue(210.2, now: start.addingTimeInterval(900), isUrgent: true), "Nothing new")
    }

    func testFormat() {
        XCTAssertEqual(Format.whole(4166.7), "4.167")
        XCTAssertEqual(Format.speed(4), "4,0")
        XCTAssertEqual(Format.clock(1930), "32:10")
        XCTAssertEqual(Format.clock(3725), "1:02:05")
    }

    func testNewsAfterAnUpdate() throws {
        let releases = ["0.18.0", "0.17.0", "0.16.1", "0.9.0"].map { Release(version: $0, date: "", title: "", text: "") }
        let name = "PadBuddyNewsTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        func news(_ values: [String: String]) -> [String] {
            defaults.removePersistentDomain(forName: name)
            for (key, value) in values { defaults.set(value, forKey: key) }
            return Release.news(in: releases, defaults: defaults).map(\.version)
        }
        XCTAssertEqual(news([:]), [], "Nothing on a new installation")
        XCTAssertEqual(defaults.string(forKey: "lastVersion"), "0.18.0", "and the next update counts from here")
        XCTAssertEqual(news(["belt": "x"]), ["0.18.0", "0.17.0"], "From a version that did not note itself")
        XCTAssertEqual(news(["lastVersion": "0.9.0"]), ["0.18.0", "0.17.0", "0.16.1"], "Skipped versions are included, 0.16 is newer than 0.9")
        XCTAssertEqual(news(["lastVersion": "0.18.0"]), [])
        XCTAssertEqual(news(["lastVersion": "0.17.0"]), ["0.18.0"])
        XCTAssertEqual(defaults.string(forKey: "lastVersion"), "0.17.0", "Still new until it was shown")
        Release.markSeen(releases, defaults: defaults)
        XCTAssertEqual(Release.news(in: releases, defaults: defaults), [])
        defaults.removePersistentDomain(forName: name)
    }

    func testChangelogStartsWithThisVersion() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        XCTAssertEqual(Release.all.first?.version, version)
        XCTAssertTrue(Release.all.allSatisfy { !$0.title.isEmpty && !$0.text.isEmpty })
    }

    /// The watch app comes inside the iPhone app, with the same version.
    func testWatchAppIsEmbedded() throws {
        let watch = try XCTUnwrap(Bundle(url: Bundle.main.bundleURL.appending(path: "Watch/PadBuddyWatch.app")))
        XCTAssertEqual(watch.bundleIdentifier, "com.zotter.padbuddy.watchkitapp")
        XCTAssertEqual(watch.object(forInfoDictionaryKey: "WKCompanionAppBundleIdentifier") as? String, Bundle.main.bundleIdentifier)
        // A tap on the Live Activity opens the watch app only if the name of the attributes is listed there.
        XCTAssertEqual(watch.object(forInfoDictionaryKey: "WKSupportsLiveActivityLaunchAttributeTypes") as? [String], ["\(WalkActivity.self)"])
        // Without these the watch cannot measure the pulse.
        XCTAssertEqual(watch.object(forInfoDictionaryKey: "WKBackgroundModes") as? [String], ["workout-processing"])
        for key in ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"] {
            XCTAssertNotNil(watch.object(forInfoDictionaryKey: key))
        }
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            XCTAssertEqual(watch.object(forInfoDictionaryKey: key) as? String, Bundle.main.object(forInfoDictionaryKey: key) as? String)
        }
    }

    /// The extension for the Live Activity, with the same version.
    func testWidgetIsEmbedded() throws {
        let widget = try XCTUnwrap(Bundle(url: Bundle.main.bundleURL.appending(path: "PlugIns/PadBuddyWidget.appex")))
        XCTAssertEqual(widget.bundleIdentifier, "com.zotter.padbuddy.widget")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool, true)
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            XCTAssertEqual(widget.object(forInfoDictionaryKey: key) as? String, Bundle.main.object(forInfoDictionaryKey: key) as? String)
        }
    }

    // MARK: Live Activity

    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func status(_ phase: WalkStatus.Phase = .walking, second: Double, counted: Double? = nil, speed: Double = 3) -> WalkStatus {
        let seconds = counted ?? second
        return WalkStatus(phase: phase, steps: seconds * 1.25, speed: speed, kilometers: seconds * speed / 3600, calories: seconds / 20,
                          seconds: seconds, now: start.addingTimeInterval(second))
    }

    func testActivityIsUpdatedEveryFewSeconds() {
        var pacer = WalkStatusPacer()
        let sent = (0...60).filter { pacer.next(status(second: Double($0)), now: start.addingTimeInterval(Double($0))) != nil }
        XCTAssertEqual(sent, Array(stride(from: 0, through: 60, by: 5)))
    }

    func testActivityShowsSpeedAndPauseAtOnce() {
        var pacer = WalkStatusPacer()
        XCTAssertNotNil(pacer.next(status(second: 10), now: start.addingTimeInterval(10)))
        XCTAssertNil(pacer.next(status(second: 11), now: start.addingTimeInterval(11)))
        XCTAssertEqual(pacer.next(status(second: 12, speed: 3.5), now: start.addingTimeInterval(12))?.speed, 3.5)
        XCTAssertEqual(pacer.next(status(.paused, second: 13), now: start.addingTimeInterval(13))?.phase, .paused)
        // Nothing changes during the pause, still a sign of life now and then.
        XCTAssertNil(pacer.next(status(.paused, second: 27, counted: 13), now: start.addingTimeInterval(27)))
        XCTAssertNotNil(pacer.next(status(.paused, second: 28, counted: 13), now: start.addingTimeInterval(28)))
    }

    func testActivityClockDoesNotJitterButFollowsAPause() {
        var pacer = WalkStatusPacer()
        XCTAssertEqual(pacer.next(status(second: 10), now: start.addingTimeInterval(10))?.clockStart, start)
        XCTAssertEqual(pacer.next(status(second: 15, counted: 14), now: start.addingTimeInterval(15))?.clockStart, start)
        XCTAssertNil(status(.paused, second: 20).clockStart)
        XCTAssertEqual(pacer.next(status(second: 60, counted: 20), now: start.addingTimeInterval(60))?.clockStart, start.addingTimeInterval(40))
    }

    func testActivityBecomesOutdated() {
        XCTAssertEqual(status(second: 10).staleDate(now: start), start.addingTimeInterval(30))
        XCTAssertGreaterThan(30, WalkStatusPacer.refresh)
        XCTAssertNil(status(.disconnected, second: 10).staleDate(now: start))
    }
}
