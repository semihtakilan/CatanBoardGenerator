import XCTest

/// Scores a game of Harmonies from the sheets to the memory it leaves: three players,
/// two of them level on points, the app closed in between.
///
/// The test starts from an empty phone and is walked in Turkish.
final class HarmoniesTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(fresh: Bool) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        // The drawn world stands still, so the screen comes to rest.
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
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "harmonies-%02d-%@.png", shot, name))
            try? image.pngRepresentation.write(to: url)
        }
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label] }

    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    /// A section's small heading. It is shown in capitals, by Turkish rules (i → İ, ı → I);
    /// what it reports may be either form.
    private func heading(_ label: String) -> XCUIElement {
        let capitals = label.uppercased(with: Locale(identifier: "tr_TR"))
        return app.staticTexts.matching(NSPredicate(format: "label == %@ OR label == %@", label, capitals)).firstMatch
    }

    private func element(containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func labelled(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func expect(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message.isEmpty ? "missing: \(element)" : message, file: file, line: line)
    }

    private func expectGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        wait(for: [gone], timeout: 5)
    }

    /// What the open sheet adds up to, as it says it.
    private func expectPoints(_ points: Int, file: StaticString = #filePath, line: UInt = #line) {
        let shown = app.staticTexts["sheet.points"]
        expect(shown, file: file, line: line)
        let right = expectation(for: NSPredicate(format: "label == %@", "\(points) puan"), evaluatedWith: shown)
        wait(for: [right], timeout: 3)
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

    /// Taps a counter's plus, or its minus, so many times.
    private func step(_ id: String, _ times: Int = 1, down: Bool = false) {
        let button = app.buttons["\(id).\(down ? "minus" : "plus")"]
        // Back up from the numbers, where the screen is small.
        for _ in 0..<3 where !button.exists || !button.isHittable { app.swipeDown(velocity: .slow) }
        expect(button)
        for _ in 0..<times { button.tap() }
    }

    /// A card worth one of the numbers printed on the animal cards: one tap.
    private func addCard(_ points: Int) {
        let number = app.buttons["card.pick.\(points)"]
        // On a small phone the last numbers are further down.
        for _ in 0..<3 where !number.exists || !number.isHittable { app.swipeUp(velocity: .slow) }
        expect(number)
        number.tap()
    }

    /// A card worth any other number, as a spirit card may be: typed.
    private func addOtherCard(_ points: Int) {
        app.buttons["card.other"].tap()
        let field = app.alerts.textFields.firstMatch
        expect(field)
        field.typeText("\(points)")
        app.alerts.buttons["Ekle"].tap()
        expectGone(app.alerts.firstMatch)
    }

    // MARK: The game

    func testScoreAGame() {
        launch(fresh: true)
        // The score sheet is one of the cards on the list of games.
        let card = app.buttons["game.harmonies"]
        expect(card)
        app.swipeUp()
        XCTAssertTrue(card.label.contains("Harmonies"), card.label)
        XCTAssertTrue(card.label.contains("Oyun sonu puanlaması"), card.label)
        snap("games")
        card.tap()
        expect(app.navigationBars["Harmonies"])

        // Two to four players, on one side of the board.
        XCTAssertFalse(app.buttons["Puanlamaya başla"].isEnabled)
        addPlayer("Kuzey")
        addPlayer("Güney")
        addPlayer("Doğu")
        expect(text("Su, en uzun nehre göre puan verir."))
        app.buttons["B yüzü · adalar"].tap()
        expect(text("Su, her ada için 5 puan verir."))
        app.buttons["A yüzü · nehir"].tap()
        snap("setup")
        app.buttons["Puanlamaya başla"].tap()

        // The result waits for every sheet.
        expect(text("Puan kâğıtları"))
        XCTAssertFalse(app.buttons["Sonucu göster"].isEnabled)
        expect(text("Kâğıdını doldurmak için bir oyuncuya dokun."))

        // Kuzey: trees 1 + 2 × 3 + 7 = 14, mountains 2 × 3 = 6, fields 10, a building 5,
        // a river of four 8, cards 10 + 9 = 19. 62 in all.
        app.buttons["seat.0"].tap()
        expectPoints(0)
        step("bushes")
        step("trees", 2)
        step("tallTrees")
        expectPoints(14)
        XCTAssertEqual(app.staticTexts["sheet.lines"].label, "Ağaçlar 14")
        // A tile is tapped once for each piece, and its small minus takes one back.
        XCTAssertEqual(app.buttons["trees.plus"].label, "Ağaç: 2")
        snap("sheet-top")
        step("mountain2", 2)
        expectPoints(20)
        step("fields", 3)
        step("fields", down: true)
        expectPoints(30)
        step("buildings")
        step("water", 4)
        expectPoints(43)
        addCard(10)
        addCard(9)
        expectPoints(62)
        // A card tapped is taken off again.
        app.buttons["card.1"].tap()
        expectPoints(53)
        addCard(9)
        expectPoints(62)
        snap("sheet-cards")

        XCTAssertEqual(app.staticTexts["sheet.lines"].label, "Ağaçlar 14 · Dağlar 6 · Tarlalar 10 · Binalar 5 · Su 8 · Hayvanlar 19")

        // The sheet moves on round the table. Güney: a field 5, a river of three 5, a spirit
        // card of 52: 62 too.
        app.buttons["sheet.next"].tap()
        expect(text("Güney"))
        expectPoints(0)
        step("fields")
        step("water", 3)
        addOtherCard(52)
        expectPoints(62)

        // Doğu: three bushes.
        app.buttons["sheet.next"].tap()
        expect(text("Doğu"))
        step("bushes", 3)
        expectPoints(3)
        // Every sheet is in: there is nobody to move on to.
        expectGone(app.buttons["sheet.next"])
        app.buttons["sheet.done"].tap()

        XCTAssertTrue(app.buttons["seat.0"].label.contains("Kuzey, 62 puan"), app.buttons["seat.0"].label)
        snap("sheets")
        XCTAssertTrue(app.buttons["Sonucu göster"].isEnabled)
        app.buttons["Sonucu göster"].tap()

        // Level on points: nothing is saved before the tie is settled.
        expect(text("Puanlar eşit"))
        expect(heading("Beraberlik"))
        app.swipeUp()
        XCTAssertFalse(app.buttons["Anılara kaydet"].isEnabled)
        expect(text("Kaydetmek için kazananı belirle."))
        app.swipeDown()

        // Two cubes each: still level, so the group names one.
        step("cubes.0", 2)
        step("cubes.1", 2)
        expect(app.buttons["name.1"])
        snap("tiebreak")
        app.buttons["name.1"].tap()
        expect(text("Güney kazandı"))
        // One more cube for Kuzey settles it by the rules.
        step("cubes.0")
        expect(text("Kuzey kazandı"))
        expectGone(app.buttons["name.1"])

        // Closing the app loses nothing: the card says a scoring is on, and leads back to it.
        app.terminate()
        launch(fresh: false)
        let again = app.buttons["game.harmonies"]
        if !again.waitForExistence(timeout: 5) || !again.isHittable { app.swipeUp() }
        XCTAssertTrue(again.label.contains("Puanlama sürüyor"), again.label)
        again.tap()
        expect(text("Kuzey kazandı"))
        snap("result")

        // A sheet can still be corrected: Doğu had two bushes, not three.
        app.swipeUp()
        app.buttons["Kâğıtlara dön"].tap()
        expect(text("Puan kâğıtları"))
        app.buttons["seat.2"].tap()
        expectPoints(3)
        step("bushes", down: true)
        expectPoints(2)
        app.buttons["sheet.done"].tap()
        app.buttons["Sonucu göster"].tap()
        expect(text("Kuzey kazandı"))

        // Saved, it opens as a memory with its points line by line.
        app.swipeUp()
        app.buttons["Anılara kaydet"].tap()
        expect(heading("Puanlar"))
        expect(text("Kuzey kazandı"))
        expect(labelled("Harmonies"))
        expect(element(containing: "1. sıra: Kuzey, 62 puan"))
        expect(element(containing: "3. sıra: Doğu, 2 puan"))
        app.swipeUp()
        expect(heading("Kalem kalem"))
        expect(labelled("Ağaçlar: Kuzey 14, Güney 0, Doğu 2"))
        expect(labelled("Hayvanlar: Kuzey 19, Güney 52, Doğu 0"))
        snap("memory")

        // A scored game keeps its game and its table: the form offers the photo and the story only.
        app.buttons["Düzenle"].tap()
        expect(text("Anıyı düzenle"))
        XCTAssertFalse(heading("Hangi oyun?").exists)
        XCTAssertFalse(heading("Kim kazandı?").exists)
        app.buttons["Vazgeç"].tap()
        expectGone(text("Anıyı düzenle"))

        // The win counts in the standings, and the sheet is free for the next game.
        let back = app.buttons["BackButton"]
        if back.exists { back.tap() } else { app.buttons.matching(NSPredicate(format: "label IN {'Anılar', 'Geri'}")).firstMatch.tap() }
        snap("memories")
        tab("Oyuncular").tap()
        expect(element(containing: "1 galibiyet"))
        tab("Oyunlar").tap()
        expect(app.buttons["Puanlamaya başla"])
        XCTAssertTrue(app.buttons["Oynayan: Kuzey"].isSelected)
    }
}
