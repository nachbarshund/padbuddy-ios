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

    func testWalkInSmallStepsEndsAtTheGoal() {
        var walk = Walk(speed: 4, goalMinutes: 45, body: person)
        for _ in 0..<20_000 { walk.advance(by: 0.31) }
        XCTAssertTrue(walk.isDone)
        XCTAssertEqual(walk.seconds, 2700)
        XCTAssertEqual(walk.steps, 4166.67, accuracy: 0.1)
        XCTAssertEqual(walk.averageSpeed, 4, accuracy: 0.001)
    }

    func testRunnerUsesTheClockAndPauses() throws {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        func after(_ seconds: Double) -> Date { begin.addingTimeInterval(seconds) }
        let runner = WalkRunner(walk: Walk(speed: 4, goalMinutes: 45, body: person), pace: 60, now: begin)
        runner.tick(now: after(10))
        XCTAssertEqual(runner.walk.seconds, 600, accuracy: 0.001)
        runner.togglePause(now: after(10))
        runner.togglePause(now: after(25))
        XCTAssertEqual(runner.walk.seconds, 600, accuracy: 0.001)
        runner.setSpeed(6, now: after(25))
        let record = try XCTUnwrap(runner.finish(now: after(35)))
        XCTAssertEqual(record.minutes, 20, accuracy: 0.001)
        XCTAssertEqual(record.speed, 5, accuracy: 0.001)
        XCTAssertEqual(record.end, after(35))
    }

    func testVeryShortWalkIsNotKept() {
        let begin = Date(timeIntervalSinceReferenceDate: 0)
        let runner = WalkRunner(walk: Walk(speed: 4, goalMinutes: 45, body: person), pace: 1, now: begin)
        XCTAssertNil(runner.finish(now: begin.addingTimeInterval(5)))
    }

    func testStoreKeepsCorrectsAndResets() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = WalkStore(defaults: defaults)
        let examples = store.records.count
        XCTAssertGreaterThan(examples, 0)

        var walk = Walk(speed: 4, goalMinutes: 45, body: person)
        walk.advance(by: 2700)
        let record = WalkRecord(walk, end: .now)
        store.add(record)
        store.correct(record.id, speed: 5)
        XCTAssertEqual(store.latest?.id, record.id)

        let reopened = WalkStore(defaults: defaults)
        let corrected = try XCTUnwrap(reopened.record(record.id))
        XCTAssertEqual(corrected.kilometers, 3.75, accuracy: 0.001)
        XCTAssertEqual(corrected.steps, WalkMath.steps(speed: 5, minutes: 45, body: person), accuracy: 0.001)

        reopened.resetExamples()
        XCTAssertEqual(reopened.records.count, examples)
        XCTAssertNil(reopened.record(record.id))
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
        XCTAssertEqual(control.timeout(), .stop)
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

    func testFormat() {
        XCTAssertEqual(Format.whole(4166.7), "4.167")
        XCTAssertEqual(Format.speed(4), "4,0")
        XCTAssertEqual(Format.clock(1930), "32:10")
        XCTAssertEqual(Format.clock(3725), "1:02:05")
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
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            XCTAssertEqual(watch.object(forInfoDictionaryKey: key) as? String, Bundle.main.object(forInfoDictionaryKey: key) as? String)
        }
    }
}
