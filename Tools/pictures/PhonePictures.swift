import XCTest

/// Uses the real app like a person would. Only the walks of the last days and the walk that already runs are sample data, see seed.py.
final class PhonePictures: XCTestCase {
    private let app = XCUIApplication()

    private func arguments(_ name: String) throws -> [String] {
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["SEEDS"])
        return try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: "\(folder)/\(name).json")))
    }

    func testPictures() throws {
        continueAfterFailure = true
        app.launchArguments = try arguments("closed")
        app.launch()
        XCTAssert(app.staticTexts["Diese Woche"].waitForExistence(timeout: 90))
        sleep(3)
        shot("1-start")
        app.staticTexts["Ohne Verbindung trainieren"].firstMatch.tap()
        XCTAssert(app.buttons["Starten"].waitForExistence(timeout: 60))
        sleep(2)
        shot("2-tempo")
        app.terminate()

        // The app goes on with the open walk on its own, as after a restart.
        app.launchArguments = try arguments("open")
        app.launch()
        XCTAssert(app.buttons["Abschließen"].waitForExistence(timeout: 90))
        sleep(3)
        shot("3-training")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        shot("4-training-quer")
        XCUIDevice.shared.orientation = .portrait
        sleep(4)
        app.buttons["Abschließen"].tap()
        sleep(12)
        shot("x-health")
        for label in ["Alle aktivieren", "Turn On All"] where app.descendants(matching: .any)[label].firstMatch.exists {
            app.descendants(matching: .any)[label].firstMatch.tap()
        }
        sleep(2)
        for label in ["Erlauben", "Allow"] where app.buttons[label].firstMatch.exists { app.buttons[label].firstMatch.tap() }
        _ = app.staticTexts["In Apple Health gespeichert"].waitForExistence(timeout: 60)
        sleep(2)
        shot("5-ergebnis")
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        if name.hasPrefix("x-") { print(app.debugDescription) }
    }
}
