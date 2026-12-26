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
    private func expectPoints(_ points: Int, seat: Int, file: StaticString = #filePath, line: UInt = #line) {
        let shown = app.buttons["points.\(seat)"]
        expect(shown, file: file, line: line)
        let right = expectation(for: NSPredicate(format: "label ENDSWITH %@", ": \(points) puan"), evaluatedWith: shown)
        wait(for: [right], timeout: 3)
    }

    // MARK: Okey

    func testOkeyInPairs() {
        launch(fresh: true)
        reach(app.buttons["game.okey"])
        snap("games")
        app.buttons["game.okey"].tap()
        expect(app.navigationBars["Okey"])
        addPlayers(["Kuzey", "Güney", "Doğu"])
        app.buttons["Eşli"].tap()
        XCTAssertFalse(app.buttons["Saymaya başla"].isEnabled)
        addPlayers(["Batı"])
        // Kuzey plays with Batı; the other two are a pair by themselves.
        expect(text("Kuzey kiminle eş?"))
        let west = app.descendants(matching: .any)["partner"].buttons["Batı"]
        reach(west)
        west.tap()
        expect(text("Kuzey + Batı  ·  Güney + Doğu"))
        snap("setup")
        reach(app.buttons["Saymaya başla"])
        app.buttons["Saymaya başla"].tap()

        // Kuzey finishes with the okey: 4 off the other pair. Güney showed the indicator: 1 off Kuzey's.
        expect(text("1. el"))
        snap("table")
        app.buttons["Eli bitir"].tap()
        expect(app.buttons["finisher.0"])
        XCTAssertFalse(app.buttons["hand.save"].isEnabled)
        app.buttons["finisher.0"].tap()
        app.buttons["finish.okey"].tap()
        app.buttons["shower.1"].tap()
        snap("hand")
        app.buttons["hand.save"].tap()
        expect(text("2. el"))
        expect(text("Kuzey: 19 puan"))
        expect(text("Batı: 19 puan"))
        expect(text("Güney: 16 puan"))
        expect(text("Doğu: 16 puan"))
        snap("table-2")

        // It was with pairs too: the last hand is put right.
        menu("Son eli düzelt")
        expect(app.buttons["finish.pairsOkey"])
        XCTAssertTrue(app.buttons["finish.okey"].isSelected)
        app.buttons["finish.pairsOkey"].tap()
        app.buttons["hand.save"].tap()
        expect(text("Güney: 12 puan"))

        // 101 keeps a game of its own.
        app.buttons["101 Okey"].tap()
        expect(app.buttons["Saymaya başla"])
        app.navigationBars.buttons["Oyunlar"].tap()
        reach(app.buttons["game.okey"])
        XCTAssertTrue(app.buttons["game.okey"].label.contains("2. el sürüyor"), app.buttons["game.okey"].label)
        app.terminate()
        launch(fresh: false)
        reach(app.buttons["game.okey"])
        app.buttons["game.okey"].tap()
        app.buttons["Okey"].firstMatch.tap()
        expect(text("Güney: 12 puan"))

        // Two more hands and the other pair has nothing left.
        for finish in ["finish.pairsOkey", "finish.pairs"] {
            app.buttons["Eli bitir"].tap()
            expect(app.buttons["finisher.2"])
            app.buttons["finisher.2"].tap()
            app.buttons[finish].tap()
            app.buttons["hand.save"].tap()
        }
        expect(text("Kuzey ve Batı kazandı"))
        expect(element(containing: "19 puan · 3 el"))
        snap("result")
        reach(app.buttons["Anılara kaydet"])
        app.buttons["Anılara kaydet"].tap()
        expect(text("Kuzey ve Batı kazandı"))
        snap("memory")

        // The win counts for both.
        // The memory's page has no tab bar: back to the list first.
        let back = app.buttons["BackButton"]
        if back.exists { back.tap() } else { app.buttons.matching(NSPredicate(format: "label IN {'Anılar', 'Geri'}")).firstMatch.tap() }
        let inBar = app.tabBars.buttons["Oyuncular"]
        (inBar.waitForExistence(timeout: 3) ? inBar : app.buttons["Oyuncular"].firstMatch).tap()
        expect(element(containing: "Kuzey"))
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Batı' AND label CONTAINS '1 galibiyet'")).firstMatch.waitForExistence(timeout: 5), true)
        snap("players")
    }

    // MARK: 101

    func test101Alone() {
        launch(fresh: true)
        reach(app.buttons["game.okey"])
        app.buttons["game.okey"].tap()
        app.buttons["101 Okey"].tap()
        expect(app.navigationBars["101 Okey"])
        addPlayers(["Kuzey", "Güney", "Doğu", "Batı"])
        reach(app.buttons["length.minus"])
        for _ in 0..<9 { app.buttons["length.minus"].tap() }
        XCTAssertEqual(app.staticTexts["length.value"].label, "El sayısı: 2")
        snap("setup")
        reach(app.buttons["Saymaya başla"])
        app.buttons["Saymaya başla"].tap()

        // Güney throws a playable tile away twice, once by mistake of the thumb.
        expect(text("1. el / 2"))
        app.buttons["mistake.1.plus"].tap()
        app.buttons["mistake.1.plus"].tap()
        app.buttons["mistake.1.minus"].tap()
        snap("table")

        // Kuzey finishes; Güney has 30 left, Doğu opened with pairs and has 20, Batı never opened.
        app.buttons["Eli bitir"].tap()
        expect(app.buttons["finisher.0"])
        app.buttons["finisher.0"].tap()
        expectPoints(-101, seat: 0)
        expectPoints(303, seat: 1)
        reach(app.buttons["points.1"])
        app.descendants(matching: .any)["opening.1"].buttons["Açtı"].tap()
        XCTAssertFalse(app.buttons["hand.save"].isEnabled)
        app.textFields["tiles.1"].tap()
        app.textFields["tiles.1"].typeText("30")
        expectPoints(131, seat: 1)
        snap("hand")
        app.buttons["hand.typed"].tap()
        reach(app.buttons["points.2"])
        app.descendants(matching: .any)["opening.2"].buttons["Çift"].tap()
        reach(app.textFields["tiles.2"])
        app.textFields["tiles.2"].tap()
        app.textFields["tiles.2"].typeText("20")
        app.buttons["hand.typed"].tap()
        expectPoints(40, seat: 2)
        reach(app.buttons["points.3"])
        expectPoints(202, seat: 3)
        snap("hand-all")
        app.buttons["hand.save"].tap()
        expect(text("2. el / 2"))
        expect(text("Kuzey: -101 puan"))
        expect(text("Güney: 131 puan"))
        snap("table-2")

        // Straight from the hand: everybody else writes 404, unless the group says otherwise.
        app.buttons["Eli bitir"].tap()
        expect(app.buttons["finisher.3"])
        app.buttons["finisher.3"].tap()
        app.buttons["finish.straight"].tap()
        expectPoints(404, seat: 0)
        expectPoints(-202, seat: 3)
        reach(app.buttons["points.0"])
        app.buttons["points.0"].tap()
        let field = app.alerts.textFields.firstMatch
        expect(field)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "50")
        app.alerts.buttons["Yaz"].tap()
        expectPoints(50, seat: 0)
        app.buttons["hand.save"].tap()

        // −101 + 50 is the lowest total.
        expect(text("Kuzey kazandı"))
        expect(element(containing: "1. sıra: Kuzey, -51 puan"))
        expect(element(containing: "2. sıra: Batı, 0 puan"))
        snap("result")
        reach(app.buttons["Anılara kaydet"])
        app.buttons["Anılara kaydet"].tap()
        expect(text("Kuzey kazandı"))
        snap("memory")
    }
}
