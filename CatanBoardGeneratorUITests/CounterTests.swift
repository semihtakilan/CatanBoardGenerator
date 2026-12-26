import XCTest

/// Counts a card game from the first card to the memory it leaves: three players, two
/// rounds, the app closed in between.
///
/// The test starts from an empty phone and is walked in Turkish.
final class CounterTests: XCTestCase {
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
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "counter-%02d-%@.png", shot, name))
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

    private func expect(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message.isEmpty ? "missing: \(element)" : message, file: file, line: line)
    }

    private func expectGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        wait(for: [gone], timeout: 5)
    }

    /// What the open hand is worth, as the sheet says it.
    private func expectPoints(_ points: Int, file: StaticString = #filePath, line: UInt = #line) {
        let shown = app.staticTexts["hand.points"]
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

    private func tapCards(_ numbers: [Int]) {
        for number in numbers { app.buttons["card.\(number)"].tap() }
    }

    // MARK: The game

    func testCountAGame() {
        launch(fresh: true)
        // A new phone opens on the list of games; the counter is one of its cards.
        let card = app.buttons["game.flip7"]
        expect(card)
        XCTAssertTrue(card.label.contains("200 puana kadar"), card.label)
        card.tap()
        expect(app.navigationBars["Flip 7"])

        // With nobody on the roster the name field is already open; the game needs two.
        XCTAssertFalse(app.buttons["Saymaya başla"].isEnabled)
        addPlayer("Kuzey")
        expect(text("En az iki oyuncu seç."))
        addPlayer("Güney")
        addPlayer("Doğu")
        XCTAssertTrue(app.buttons["Saymaya başla"].isEnabled)
        snap("setup")
        app.buttons["Saymaya başla"].tap()

        // Round 1. With no hand in, closing the round asks first: everybody may have bust,
        // or it was a slip of the thumb.
        expect(text("1. tur"))
        expect(text("Kartlarını girmek için bir oyuncuya dokun."))
        snap("round-empty")
        app.buttons["Turu bitir"].tap()
        let nobody = app.alerts["Bu tur kimse puan almadı mı?"]
        expect(nobody)
        expect(nobody.staticTexts["Hiç kart girilmedi. 1. turda herkes 0 puan alır."])
        nobody.buttons["Vazgeç"].tap()
        expect(text("1. tur"))

        // Kuzey: 12 and 7, doubled, plus 6: (12 + 7) × 2 + 6 = 44.
        app.buttons["seat.0"].tap()
        expect(heading("Sayı kartları"))
        expectPoints(0)
        tapCards([12, 7])
        expectPoints(19)
        app.buttons["extra.double"].tap()
        expectPoints(38)
        app.buttons["extra.6"].tap()
        expectPoints(44)
        expect(text("(7 + 12) × 2 + 6"))
        // A card tapped again goes back to the deck.
        app.buttons["card.7"].tap()
        expectPoints(30)
        app.buttons["card.7"].tap()
        expectPoints(44)
        snap("hand")

        // One hand is in: the round could be closed, and the others would get nothing.
        app.buttons["hand.close"].tap()
        XCTAssertTrue(app.buttons["Turu bitir"].isEnabled)
        expect(text("Kart girilmeyenler 0 puan alır."))
        app.buttons["seat.0"].tap()
        expectPoints(44)

        // The sheet moves on round the table. Güney busts.
        app.buttons["hand.next"].tap()
        expect(text("Güney"))
        expectPoints(0)
        tapCards([5, 9])
        expectPoints(14)
        app.buttons["hand.bust"].tap()
        expectPoints(0)
        expect(text("Battı: bu tur puan yok"))
        snap("bust")

        // Doğu turns seven different numbers: 0 + … + 6 = 21, and 15 more. An eighth is not taken.
        app.buttons["hand.next"].tap()
        expect(text("Doğu"))
        tapCards([0, 1, 2, 3, 4, 5, 6])
        expectPoints(36)
        XCTAssertFalse(app.buttons["card.7"].isEnabled)
        expect(element(containing: "Yedi farklı sayı: 15 puan daha"))
        snap("seven")
        // Every hand is in: the sheet has nobody to move on to.
        expectGone(app.buttons["hand.next"])
        app.buttons["hand.done"].tap()

        expect(text("+44"))
        expect(text("Battı"))
        expect(text("+36"))
        snap("round-full")
        XCTAssertTrue(app.buttons["Turu bitir"].isEnabled)
        app.buttons["Turu bitir"].tap()
        expect(text("2. tur"))
        expect(heading("Şimdiye kadarki turlar"))

        // The list of games says a game is on, and its card leads back into it.
        app.navigationBars.buttons["Oyunlar"].tap()
        expect(card)
        XCTAssertTrue(card.label.contains("2. tur sürüyor"), card.label)
        snap("games")
        card.tap()
        expect(text("2. tur"))

        // Closing the app in the middle of a game loses nothing. The app opens on the list
        // of games, and the card leads back into the game.
        app.terminate()
        launch(fresh: false)
        expect(card)
        XCTAssertTrue(card.label.contains("2. tur sürüyor"), card.label)
        card.tap()
        expect(text("2. tur"))
        expect(app.buttons["seat.0"])
        XCTAssertTrue(app.buttons["seat.0"].label.contains("Kuzey, 44 puan"), app.buttons["seat.0"].label)
        XCTAssertTrue(app.buttons["seat.2"].label.contains("Doğu, 36 puan"), app.buttons["seat.2"].label)
        snap("round-2")

        // Round 2. Kuzey: 6 to 12 doubled is 126, every extra card 30, seven numbers 15: 171.
        app.buttons["seat.0"].tap()
        tapCards([6, 7, 8, 9, 10, 11, 12])
        app.buttons["extra.double"].tap()
        for extra in [2, 4, 6, 8, 10] { app.buttons["extra.\(extra)"].tap() }
        expectPoints(171)
        // The other two scored nothing: their hands are not entered at all.
        app.buttons["hand.close"].tap()
        expect(text("Kart girilmeyenler 0 puan alır."))
        app.buttons["Turu bitir"].tap()

        // 44 + 171 = 215: past 200, so the game is over.
        expect(text("Kuzey kazandı"))
        expect(text("2 turda 215 puan"))
        expect(element(containing: "1. sıra: Kuzey, 215 puan"))
        expect(element(containing: "2. sıra: Doğu, 36 puan"))
        expect(element(containing: "3. sıra: Güney, 0 puan"))
        snap("result")

        // The last round can be taken back and closed again.
        app.swipeUp()
        app.buttons["Son turu geri al"].tap()
        expect(text("2. tur"))
        expect(text("+171"))
        app.buttons["Turu bitir"].tap()
        expect(text("Kuzey kazandı"))

        // Saved, it opens as a memory with its scores.
        app.swipeUp()
        app.buttons["Anılara kaydet"].tap()
        expect(heading("Puanlar"))
        expect(text("Kuzey kazandı"))
        // The picture carries the game's stamp.
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Flip 7'")).firstMatch)
        expect(element(containing: "1. sıra: Kuzey, 215 puan"))
        snap("memory")

        // A counted game keeps its table: the form offers the photo and the story only.
        app.buttons["Düzenle"].tap()
        expect(text("Anıyı düzenle"))
        XCTAssertFalse(heading("Kimler oynadı?").exists)
        XCTAssertFalse(heading("Kim kazandı?").exists)
        // Nor the game, which the scores settle, nor the island: a card game was not played on one.
        XCTAssertFalse(heading("Hangi oyun?").exists)
        XCTAssertFalse(text("O akşamın tahtasını ekle").exists)
        app.buttons["Vazgeç"].tap()
        expectGone(text("Anıyı düzenle"))

        // The win counts in the standings, and the counter is free for the next game.
        let back = app.buttons["BackButton"]
        if back.exists { back.tap() } else { app.buttons.matching(NSPredicate(format: "label IN {'Anılar', 'Geri'}")).firstMatch.tap() }
        snap("memories")
        tab("Oyuncular").tap()
        expect(element(containing: "Kuzey"))
        expect(element(containing: "1 galibiyet"))
        tab("Oyunlar").tap()
        expect(app.buttons["Saymaya başla"])
        // The table of the last game is picked again.
        XCTAssertTrue(app.buttons["Oynayan: Kuzey"].isSelected)
        XCTAssertTrue(app.buttons["Saymaya başla"].isEnabled)
    }
}
