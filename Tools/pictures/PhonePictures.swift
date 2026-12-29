import XCTest

/// Uses the real app like a person would. Only the walks of the last days and the half hour already walked are sample data.
final class PhonePictures: XCTestCase {
    private let app = XCUIApplication()

    func testPictures() throws {
        continueAfterFailure = true
        let body = BodyData()
        let now = Date.now
        func walk(from start: Date, minutes: Int, speed: Double) -> BeltWalk {
            var walk = BeltWalk(body: body)
            for second in stride(from: 0, through: minutes * 60, by: 30) {
                walk.received(seconds: second, speed: speed, now: start.addingTimeInterval(Double(second)))
            }
            return walk
        }
        let calendar = Calendar.current
        let records: [WalkRecord] = [(1, 17, 5, 38, 3.4), (2, 12, 30, 52, 3.2), (3, 18, 10, 31, 3.8), (4, 8, 45, 45, 3.0), (6, 16, 20, 40, 3.5)].compactMap { days, hour, minute, minutes, speed in
            guard let day = calendar.date(byAdding: .day, value: -days, to: now),
                  let start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return nil }
            var record = walk(from: start, minutes: minutes, speed: speed).record
            record?.source = .manual
            return record
        }
        let begin = now.addingTimeInterval(-32 * 60)
        let open = ManualWalk(belt: .init(speed: 3.2, begin: begin, clock: now), walk: walk(from: begin, minutes: 32, speed: 3.2))
        var arguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-lastVersion", "99.0.0", "-addsStepsToHealth", "NO"]
        func seed(_ key: String, _ value: some Encodable) throws {
            arguments += ["-" + key, "<" + (try JSONEncoder().encode(value)).map { String(format: "%02x", $0) }.joined() + ">"]
        }
        try seed("body", body)
        try seed("records", records)

        app.launchArguments = arguments
        app.launch()
        XCTAssert(app.staticTexts["Diese Woche"].waitForExistence(timeout: 30))
        shot("1-start")
        app.buttons.containing(.staticText, identifier: "Ohne Verbindung trainieren").firstMatch.tap()
        XCTAssert(app.buttons["Starten"].waitForExistence(timeout: 10))
        shot("2-tempo")
        app.terminate()

        // The app goes on with the open walk on its own, as after a restart.
        try seed("manualWalk", open)
        app.launchArguments = arguments
        app.launch()
        XCTAssert(app.buttons["Abschließen"].waitForExistence(timeout: 30))
        sleep(3)
        shot("3-training")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("4-training-quer")
        XCUIDevice.shared.orientation = .portrait

        // The watch may end the walk, otherwise it ends here.
        if !app.staticTexts["Einheit"].waitForExistence(timeout: 420) { app.buttons["Abschließen"].tap() }
        allowHealth()
        _ = app.staticTexts["In Apple Health gespeichert"].waitForExistence(timeout: 30)
        sleep(2)
        shot("5-ergebnis")
    }

    private func allowHealth() {
        sleep(5)
        shot("x-health")
        for label in ["Alle aktivieren", "Turn On All"] where app.descendants(matching: .any)[label].firstMatch.exists {
            app.descendants(matching: .any)[label].firstMatch.tap()
        }
        for label in ["Erlauben", "Allow"] where app.buttons[label].firstMatch.exists { app.buttons[label].firstMatch.tap() }
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        if name.hasPrefix("x-") { print(app.debugDescription) }
    }
}
