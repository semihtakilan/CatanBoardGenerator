import XCTest

/// Reads how a game is played: from the counter's first page before a game, and from its
/// menu in the middle of a round, which must still be there afterwards.
///
/// The test starts from an empty phone and is walked in Turkish, then looked at in English.
final class GuideTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(language: String = "tr") {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "tr" ? "tr_TR" : "en_US"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        // The drawn world stands still, so the screen comes to rest.
        app.launchEnvironment["STILL_WORLD"] = "1"
        app.launchEnvironment["FRESH_START"] = "1"
        app.launch()
    }

    // MARK: Helpers

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "guide-%02d-%@.png", shot, name))
            try? image.pngRepresentation.write(to: url)
        }
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label] }

    /// A section's heading on the page. Its name is on a button at the top as well, so it is
    /// found by its place in the guide and held to its words.
    private func section(_ id: String, _ title: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let heading = app.staticTexts["guide.section.\(id)"]
        expect(heading, file: file, line: line)
        XCTAssertEqual(heading.label, title, file: file, line: line)
        return heading
    }

    private func element(containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func expect(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message.isEmpty ? "missing: \(element)" : message, file: file, line: line)
    }

    private func expectGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        wait(for: [gone], timeout: 5)
    }

    /// Something on the page that can be seen, not only something further down it.
    private func expectOnScreen(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        expect(element, file: file, line: line)
        let seen = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: element)
        wait(for: [seen], timeout: 5)
    }

    /// Goes to a section by its button in the list at the top of the page.
    private func jump(to id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["guide.jump.\(id)"]
        expect(button, file: file, line: line)
        button.tap()
    }

    private func addPlayer(_ name: String) {
        let field = app.textFields["Yeni oyuncunun adı"]
        if !field.waitForExistence(timeout: 2) { app.buttons["Oyuncu ekle"].tap() }
        expect(field)
        field.tap()
        field.typeText(name)
        app.buttons["Ekle"].tap()
        expect(app.buttons["Oynayan: \(name)"])
    }

    // MARK: The guide

    func testReadTheRulesBeforeAndDuringAGame() {
        launch()
        app.buttons["game.flip7"].tap()
        expect(app.navigationBars["Flip 7"])

        // Before the game: from the counter's first card.
        let open = app.buttons["guide.open"]
        expect(open)
        XCTAssertEqual(open.label, "Nasıl oynanır")
        open.tap()
        expect(text("Nasıl oynanır"))
        expect(element(containing: "Şansını zorlama üzerine bir kart oyunu."))
        expect(element(containing: "3 ve üzeri"))
        expect(element(containing: "200 puan"))
        snap("top")
        expectOnScreen(section("idea", "Oyunun özü"))
        // Every section is in reach from the first screen.
        for id in ["idea", "setup", "turn", "cards", "scoring", "mistakes"] {
            XCTAssertTrue(app.buttons["guide.jump.\(id)"].isHittable, id)
        }

        // The sections by name lead to their place on the page.
        jump(to: "turn")
        expectOnScreen(section("turn", "Bir tur"))
        snap("turn")
        jump(to: "cards")
        expectOnScreen(section("cards", "Özel kartlar"))
        expect(text("Second Chance (İkinci şans)"))
        snap("cards")
        jump(to: "scoring")
        expectOnScreen(section("scoring", "Puanlama"))
        expect(element(containing: "(3 + 7 + 12) × 2 + 6 = 50"))
        snap("scoring")
        jump(to: "mistakes")
        expectOnScreen(section("mistakes", "En çok karıştırılanlar"))
        expectOnScreen(element(containing: "×2 her şeyi ikiye katlar mı?"))
        snap("mistakes")

        // The page ends by saying whose words these are.
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        expectOnScreen(element(containing: "Kutundaki kural kitapçığı farklı söylüyorsa kitapçık haklıdır."))
        snap("end")

        app.buttons["guide.close"].tap()
        expectGone(app.buttons["guide.close"])
        expect(app.buttons["Saymaya başla"])

        // In the middle of a round: from the menu, and the round is still there afterwards.
        addPlayer("Kuzey")
        addPlayer("Güney")
        app.buttons["Saymaya başla"].tap()
        expect(text("1. tur"))
        app.buttons["seat.0"].tap()
        app.buttons["card.12"].tap()
        app.buttons["hand.close"].tap()
        app.buttons["Oyun seçenekleri"].tap()
        snap("menu")
        app.buttons["Nasıl oynanır"].tap()
        expectOnScreen(section("idea", "Oyunun özü"))
        app.buttons["guide.close"].tap()
        expectGone(app.buttons["guide.close"])
        expect(text("1. tur"))
        expect(element(containing: "+12"))
    }

    func testTheGuideIsInEnglishToo() {
        launch(language: "en")
        app.buttons["game.flip7"].tap()
        let open = app.buttons["guide.open"]
        expect(open)
        XCTAssertEqual(open.label, "How to play")
        snap("en-counter")
        open.tap()
        expect(element(containing: "A card game of pushing your luck."))
        snap("en-top")
        for id in ["idea", "setup", "turn", "cards", "scoring", "mistakes"] {
            XCTAssertTrue(app.buttons["guide.jump.\(id)"].isHittable, id)
        }
        jump(to: "mistakes")
        expectOnScreen(section("mistakes", "Often played wrong"))
        expectOnScreen(element(containing: "Does ×2 double everything?"))
        snap("en-mistakes")
    }
}
