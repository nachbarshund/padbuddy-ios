import XCTest

/// Shows the walk that runs on the paired iPhone, then ends it from the watch.
final class WatchPictures: XCTestCase {
    private let app = XCUIApplication()

    func testPictures() {
        continueAfterFailure = true
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        sleep(20)
        shot("x-first")
        for _ in 0..<6 {
            for label in ["Weiter", "Überprüfen", "Alle aktivieren", "Alle anfragen erlauben", "Erlauben", "Next", "Review", "Fertig"] where app.buttons[label].firstMatch.exists {
                app.buttons[label].firstMatch.tap()
                sleep(2)
            }
        }
        sleep(15)
        shot("1-training")
        app.swipeRight()
        sleep(2)
        shot("2-steuerung")
        if app.buttons["Stopp"].firstMatch.exists { app.buttons["Stopp"].firstMatch.tap() }
        sleep(6)
        shot("3-ergebnis")
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .original)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        if name.hasPrefix("x-") { print(app.debugDescription) }
    }
}
