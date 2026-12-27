import XCTest

/// Plays both games of the Okey stop, each from the first hand to the memory it leaves:
/// Okey in pairs, 101 with everyone alone.
///
/// The tests start from an empty phone and are walked in Turkish.
final class OkeyTests: XCTestCase {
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
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%@-%02d-%@.png", self.name.contains("101") ? "okey101" : "okey", shot, name))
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

    private func menu(_ item: String) {
        app.buttons["Oyun seçenekleri"].tap()
        expect(app.buttons[item])
        app.buttons[item].tap()
    }

    /// What a player's hand is worth, as the sheet says it.
    // MARK: Okey

    private func press(_ keys: String...) { for key in keys { app.buttons["key.\(key)"].tap() } }

    private func expectTotals(_ totals: [Int], file: StaticString = #filePath, line: UInt = #line) {
        for (column, total) in totals.enumerated() {
            let shown = app.descendants(matching: .any)["total.\(column)"]
            expect(shown, file: file, line: line)
            let right = expectation(for: NSPredicate(format: "label ENDSWITH %@", ": \(total) puan"), evaluatedWith: shown)
            wait(for: [right], timeout: 3)
        }
    }

    func testOkeyInPairs() {
        launch(fresh: true)
        reach(app.buttons["game.okey"])
        snap("games")
        app.buttons["game.okey"].tap()
        addPlayers(["Kuzey", "Güney", "Doğu", "Batı"])
        app.buttons["Eşli"].tap()
        // Kuzey plays with Batı; the other two are a pair by themselves.
        let west = app.descendants(matching: .any)["partner"].buttons["Batı"]
        reach(west)
        west.tap()
        expect(text("Kuzey + Batı  ·  Güney + Doğu"))
        snap("setup")
        reach(app.buttons["Yazbozu aç"])
        app.buttons["Yazbozu aç"].tap()

        // One tap for an ordinary hand, two for a dearer one.
        expectTotals([20, 20])
        for key in ["loss.2", "loss.4", "loss.8", "loss.shown", "key.undo"] {
            XCTAssertGreaterThanOrEqual(app.buttons[key].frame.width, 44, "\(key) is wide enough for a thumb")
        }
        snap("pad")
        app.buttons["name.0"].tap()
        expectTotals([20, 18])
        app.buttons["loss.4"].tap()
        app.buttons["name.1"].tap()
        expectTotals([16, 18])
        // The indicator is a piece at the foot, not a hand.
        app.buttons["loss.shown"].tap()
        app.buttons["name.0"].tap()
        expect(app.buttons["piece.0.1"])
        expectTotals([16, 17])
        app.buttons["name.0"].tap()
        expectTotals([16, 15])
        app.buttons["key.undo"].tap()
        expectTotals([16, 17])

        // A number that is wrong is tapped and typed over.
        app.buttons["cell.1.0"].tap()
        press("8", "next")
        expectTotals([12, 17])
        expect(app.buttons["name.0"])
        snap("pad-2")

        // Closing the app loses nothing, and the road says a hand is on.
        app.terminate()
        launch(fresh: false)
        reach(app.buttons["game.okey"])
        XCTAssertTrue(app.buttons["game.okey"].label.contains("3. el sürüyor"), app.buttons["game.okey"].label)
        app.buttons["game.okey"].tap()
        expectTotals([12, 17])
        for _ in 0..<3 {
            app.buttons["loss.8"].tap()
            app.buttons["name.0"].tap()
        }
        expectTotals([12, -7])
        snap("ran-out")
        app.buttons["Kazananı gör"].tap()
        expect(text("Kuzey ve Batı kazandı"))
        expect(element(containing: "12 puan · 5 el"))
        snap("result")
        reach(app.buttons["Anılara kaydet"])
        app.buttons["Anılara kaydet"].tap()
        expect(text("Kuzey ve Batı kazandı"))
        snap("memory")
    }

    // MARK: 101

    func test101Alone() {
        launch(fresh: true)
        reach(app.buttons["game.okey"])
        app.buttons["game.okey"].tap()
        app.buttons["101 Okey"].tap()
        addPlayers(["Kuzey", "Güney", "Doğu", "Batı"])
        snap("setup")
        reach(app.buttons["Yazbozu aç"])
        app.buttons["Yazbozu aç"].tap()

        // A whole hand without leaving the keys.
        expectTotals([0, 0, 0, 0])
        app.buttons["usual.-101"].tap()
        press("3", "0", "next")
        snap("pad")
        app.buttons["usual.202"].tap()
        press("4", "0", "next")
        expectTotals([-101, 30, 202, 40])

        // Penalties are written while the hand is played, one tap and one piece each, at the
        // foot. The hand is left alone.
        press("1", "2", "next")
        app.buttons["penalty.1"].tap()
        app.buttons["penalty.1"].tap()
        app.buttons["penalty.3"].tap()
        expectTotals([-89, 232, 202, 141])
        XCTAssertGreaterThan(app.buttons["piece.0.1"].frame.minY, app.buttons["piece.1.1"].frame.minY, "they pile up from the line")
        XCTAssertGreaterThan(app.buttons["piece.1.1"].frame.minY, app.buttons["cell.open.1"].frame.maxY, "below the hands")
        snap("penalties")
        // One too many is undone, another rubbed out where it stands.
        press("undo")
        app.buttons["piece.1.1"].tap()
        press("delete")
        expectTotals([-89, 131, 202, 40])

        // Two things in one place are added up; a place passed over gets a dash.
        press("2", "0", "plus")
        app.buttons["usual.202"].tap()
        expectTotals([-89, 353, 202, 40])
        press("next")
        app.buttons["usual.-101"].tap()
        expectTotals([-89, 353, 202, -61])

        // Any number can be put right, and the last ones taken back.
        app.buttons["cell.0.1"].tap()
        press("3", "5", "next")
        expectTotals([-89, 358, 202, -61])
        press("undo")
        expectTotals([-89, 353, 202, -61])
        app.buttons["cell.0.1"].tap()
        press("3", "5", "next")
        expectTotals([-89, 358, 202, -61])
        snap("pad-2")

        // The other game has a pad of its own.
        menu("Okey yazbozuna geç")
        expect(app.buttons["Yazbozu aç"])
        app.buttons["101 Okey"].tap()
        expectTotals([-89, 358, 202, -61])

        menu("Burada bitir, kazananı gör")
        expect(text("Kuzey kazandı"))
        expect(element(containing: "1. sıra: Kuzey, -89 puan"))
        expect(element(containing: "-89 puan · 2 el"))
        snap("result")
        reach(app.buttons["Anılara kaydet"])
        expect(text("Cezalar"))
        snap("result-table")
        app.buttons["Anılara kaydet"].tap()
        expect(text("Kuzey kazandı"))
        snap("memory")
    }
}
