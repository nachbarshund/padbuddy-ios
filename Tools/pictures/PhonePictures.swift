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
        for round in 0..<4 {
            // On a slow Mac Health gives up before its sheet appears, then the app offers to try again.
            if round > 0 {
                guard app.buttons["Noch einmal versuchen"].waitForExistence(timeout: 20) else { break }
                app.buttons["Noch einmal versuchen"].tap()
            }
            sleep(20)
            shot("x-health")
            // The sheet of Health belongs to another process, asking for its buttons takes too long. So: "all on", then "allow".
            let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            screen.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.505)).tap()
            sleep(6)
            shot("x-health-on")
            screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: -127)).tap()
            sleep(8)
            if app.staticTexts["In Apple Health gespeichert"].waitForExistence(timeout: 20) { break }
        }
        _ = app.staticTexts["In Apple Health gespeichert"].waitForExistence(timeout: 60)
        sleep(2)
        shot("5-ergebnis")
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
