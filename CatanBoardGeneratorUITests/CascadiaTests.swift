import XCTest

/// Scores Cascadia from the cards laid out to the memory it leaves, and a game whose win is
/// shared.
///
/// The tests start from an empty phone and are walked in Turkish.
final class CascadiaTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(fresh: Bool) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        app.launchEnvironment["STILL_WORLD"] = "1"
        if fresh { app.launchEnvironment["FRESH_START"] = "1" }
        app.launch()
    }

    // MARK: Helpers

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%@-%02d-%@.png", self.name.contains("Shared") ? "shared" : "cascadia", shot, name))
            try? image.pngRepresentation.write(to: url)
        }
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label] }

    private func element(containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func expect(_ element: XCUIElement, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "missing: \(element)", file: file, line: line)
    }

    /// Brings something further down the page into reach.
    private func reach(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        for _ in 0..<14 where !(element.waitForExistence(timeout: 0.5) && element.isHittable) {
            let above = element.exists && element.frame.maxY < 160
            middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: above ? 130 : -130)), withVelocity: .fast, thenHoldForDuration: 0.05)
        }
        XCTAssertTrue(element.isHittable, "out of reach: \(element)", file: file, line: line)
    }

    private func addPlayers(_ names: [String]) {
        for name in names {
            let field = app.textFields["Yeni oyuncunun adı"]
            if !field.waitForExistence(timeout: 2) { app.buttons["Oyuncu ekle"].tap() }
            expect(field)
            field.tap()
            field.typeText(name)
            app.buttons["Ekle"].tap()
            expect(app.buttons["Oynayan: \(name)"])
        }
    }

    /// What the open sheet comes to so far.
    private func expectPoints(_ points: Int, file: StaticString = #filePath, line: UInt = #line) {
        let shown = app.staticTexts["sheet.points"]
        expect(shown, file: file, line: line)
        let right = expectation(for: NSPredicate(format: "label == %@", "\(points) puan"), evaluatedWith: shown)
        wait(for: [right], timeout: 3)
    }

    private func tap(_ id: String, times: Int = 1) {
        reach(app.buttons[id])
        for _ in 0..<times { app.buttons[id].tap() }
    }

    private func open(_ names: [String]) {
        launch(fresh: true)
        reach(app.buttons["game.cascadia"])
        snap("games")
        app.buttons["game.cascadia"].tap()
        expect(app.navigationBars["Cascadia"])
        addPlayers(names)
    }

    func testAGameByTheAnimalsOwnCards() {
        open(["Kuzey", "Güney"])
        let hawks = app.descendants(matching: .any)["card.hawk"].buttons["C"]
        reach(hawks)
        hawks.tap()
        snap("setup")
        reach(app.buttons["Puanlamaya başla"])
        app.buttons["Puanlamaya başla"].tap()
        expect(text("Kartlar: A A A C A"))
        XCTAssertFalse(app.buttons["Sonucu göster"].isEnabled)

        // Two pairs of bears 11, a line of three elk 9, one salmon 2, two lines of sight 6, a fox with five kinds 5.
        app.buttons["seat.0"].tap()
        expectPoints(0)
        tap("bear.plus", times: 2)
        expectPoints(11)
        tap("elk.2.plus", times: 2)
        expectPoints(29)
        app.buttons["elk.2.minus"].tap()
        expectPoints(20)
        snap("animals")
        tap("salmon.0.plus")
        tap("hawk.plus", times: 2)
        tap("fox.4.plus")
        expectPoints(33)
        // Four tiles of mountains, three of forests, two tokens.
        tap("mountains.plus", times: 4)
        tap("forests.plus", times: 3)
        tap("tokens.plus", times: 2)
        expectPoints(42)
        snap("habitats")

        app.buttons["sheet.next"].tap()
        expect(text("Güney"))
        expectPoints(0)
        tap("bear.plus")
        tap("mountains.plus", times: 5)
        tap("forests.plus", times: 3)
        expectPoints(12)
        app.buttons["sheet.done"].tap()

        // The larger mountains earn Güney 2; level forests 1 each.
        expect(element(containing: "Kuzey, 43 puan"))
        expect(element(containing: "Güney, 15 puan"))
        snap("sheets")

        // Closing the app loses nothing.
        app.terminate()
        launch(fresh: false)
        reach(app.buttons["game.cascadia"])
        app.buttons["game.cascadia"].tap()
        expect(element(containing: "Kuzey, 43 puan"))
        app.buttons["Sonucu göster"].tap()
        expect(text("Kuzey kazandı"))
        expect(element(containing: "1. sıra: Kuzey, 43 puan"))
        expect(element(containing: "2. sıra: Güney, 15 puan"))
        snap("result")
        reach(app.buttons["Anılara kaydet"])
        snap("result-table")
        app.buttons["Anılara kaydet"].tap()
        expect(text("Kuzey kazandı"))
        snap("memory")
    }

    func testASharedWinByTheFamilyCard() {
        open(["Kuzey", "Güney"])
        reach(app.buttons["Aile"])
        app.buttons["Aile"].tap()
        reach(app.buttons["Puanlamaya başla"])
        app.buttons["Puanlamaya başla"].tap()
        expect(text("Aile kartı"))
        app.buttons["seat.0"].tap()
        tap("bear.2.plus")
        snap("family")
        app.buttons["sheet.next"].tap()
        expect(text("Güney"))
        tap("elk.2.plus")
        expectPoints(9)
        app.buttons["sheet.done"].tap()
        expect(app.buttons["Sonucu göster"])
        app.buttons["Sonucu göster"].tap()
        expect(text("Kuzey ve Güney kazandı"))
        expect(text("Puanlar da doğa jetonları da eşit: galibiyeti paylaşıyorlar."))
        snap("result")
    }
}
