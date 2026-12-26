import XCTest

/// The memories on their lines: each keeps its place, whether the app was closed in between
/// or a new game night came. The phone starts with made-up game nights.
final class LinesTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(samples: Int?) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        app.launchEnvironment["STILL_WORLD"] = "1"
        if let samples {
            app.launchEnvironment["FRESH_START"] = "1"
            app.launchEnvironment["SAMPLE_MEMORIES"] = "\(samples)"
            app.launchEnvironment["SAMPLE_PHOTOS"] = ProcessInfo.processInfo.environment["SAMPLE_PHOTOS"] ?? ""
        }
        app.launch()
        app.tabBars.buttons["Anılar"].tap()
        XCTAssertTrue(app.navigationBars["Anılar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["memory"].firstMatch.waitForExistence(timeout: 5))
    }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "lines-%02d-%@.png", shot, name))
            try? image.pngRepresentation.write(to: url)
        }
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Which memory hangs where on the screen, to the nearest few points.
    private func places() -> [String: CGPoint] {
        Thread.sleep(forTimeInterval: 0.7)
        let screen = app.frame
        return app.buttons.matching(identifier: "memory").allElementsBoundByIndex.reduce(into: [:]) { found, card in
            let frame = card.frame
            if screen.contains(frame) { found[card.label] = CGPoint(x: (frame.midX / 4).rounded(), y: (frame.midY / 4).rounded()) }
        }
    }

    private func toTheGround() {
        for _ in 0..<6 { app.swipeUp(velocity: .fast) }
    }

    func testEveryMemoryKeepsItsPlace() {
        launch(samples: 10)
        snap("top")
        app.swipeUp()
        snap("middle")
        toTheGround()
        snap("ground")
        let first = places()
        XCTAssertGreaterThanOrEqual(first.count, 2)

        // Closed and opened again.
        app.terminate()
        launch(samples: nil)
        toTheGround()
        XCTAssertEqual(places(), first)

        // A new game night hangs at the top; the one before it goes down to the next free
        // place, and nobody else moves.
        app.buttons["Yeni anı ekle"].tap()
        let winner = app.buttons["Kazanan: Batı"]
        // On a small phone the winner is further down the form.
        if !winner.waitForExistence(timeout: 5) || !winner.isHittable { app.swipeUp() }
        XCTAssertTrue(winner.waitForExistence(timeout: 5))
        winner.tap()
        app.buttons["Kaydet"].tap()
        XCTAssertTrue(app.navigationBars["Anılar"].waitForExistence(timeout: 5))
        toTheGround()
        XCTAssertEqual(places(), first)
        for _ in 0..<6 { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(app.staticTexts["Batı kazandı"].waitForExistence(timeout: 5))
        snap("one-more")

        // Any of them opens.
        app.staticTexts["Batı kazandı"].tap()
        XCTAssertTrue(app.buttons["Anıyı sil"].waitForExistence(timeout: 5))
    }
}
