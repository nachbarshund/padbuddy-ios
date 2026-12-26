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
