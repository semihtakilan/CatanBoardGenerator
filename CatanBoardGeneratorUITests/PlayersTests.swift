import XCTest

/// The players on the village green: the first three on the stumps, the others below, and
/// the sea round the island. The phone starts empty, then with made-up game nights.
final class PlayersTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(samples: Int) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        app.launchEnvironment["STILL_WORLD"] = "1"
        app.launchEnvironment["FRESH_START"] = "1"
        if samples > 0 { app.launchEnvironment["SAMPLE_MEMORIES"] = "\(samples)" }
        app.launch()
    }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try? image.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "players-%02d-%@.png", shot, name)))
        }
    }

    private func place(_ rank: Int, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(rank). \(name)")).firstMatch
    }

    private func add(_ name: String) {
        app.buttons["Yeni oyuncu ekle"].tap()
        let field = app.textFields["Oyuncunun adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        app.buttons["Oyuncuyu kaydet"].tap()
        XCTAssertTrue(app.navigationBars["Oyuncular"].waitForExistence(timeout: 5))
    }

    func testTheGreenFillsUp() {
        launch(samples: 0)
        app.tabBars.buttons["Oyuncular"].tap()
        XCTAssertTrue(app.staticTexts["Henüz oyuncu yok"].waitForExistence(timeout: 5))
        snap("empty")
        app.buttons["İlk oyuncuyu ekle"].tap()
        XCTAssertTrue(app.textFields["Oyuncunun adı"].waitForExistence(timeout: 5))
        app.textFields["Oyuncunun adı"].tap()
        app.textFields["Oyuncunun adı"].typeText("Kuzey")
        app.buttons["Oyuncuyu kaydet"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kuzey: 0 oyun'")).firstMatch.waitForExistence(timeout: 5), "no place before the first game")
        snap("one")
        add("Güney")
        XCTAssertTrue(app.staticTexts["2 oyuncu"].waitForExistence(timeout: 5))
        snap("two")
    }

    func testStandingsLeadToAPlayer() {
        launch(samples: 10)
        app.tabBars.buttons["Oyuncular"].tap()
        // Ten nights in turn: the first two have won three, the others two.
        // Equals share a place: 1, 1, 3, 3.
        for (rank, name) in [(1, "Güney"), (1, "Kuzey"), (3, "Batı"), (3, "Doğu")] {
            XCTAssertTrue(place(rank, name).waitForExistence(timeout: 5), "\(rank). \(name)")
        }
        snap("four")
        // Everyone's place opens their page, on the stumps and in the grass.
        for (rank, name) in [(1, "Güney"), (1, "Kuzey"), (3, "Batı"), (3, "Doğu")] {
            place(rank, name).tap()
            XCTAssertTrue(app.buttons["Düzenle"].waitForExistence(timeout: 5), "\(name) opens")
            app.navigationBars.buttons["Oyuncular"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["4 oyuncu"].waitForExistence(timeout: 5))
        }
        for name in ["Marmara", "Karadeniz", "Ege", "Akdeniz", "Trakya", "Anadolu"] { add(name) }
        XCTAssertTrue(app.staticTexts["10 oyuncu"].waitForExistence(timeout: 5))
        snap("ten")
        app.swipeUp()
        app.swipeUp()
        snap("ten-end")
        app.swipeDown()
        app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1. '")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Düzenle"].waitForExistence(timeout: 5))
        snap("page")
    }

    func testTheIslandInTheSea() {
        launch(samples: 0)
        app.buttons["game.island"].tap()
        XCTAssertTrue(app.buttons["island.build"].waitForExistence(timeout: 5))
        snap("choices")
        app.buttons["island.build"].tap()
        XCTAssertTrue(app.buttons["Karıştır"].waitForExistence(timeout: 5))
        snap("sea")
        app.buttons["Ada ayarları"].tap()
        app.buttons["Klasik"].tap()
        snap("settings")
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.buttons["Klasik"].waitForNonExistence(timeout: 5))
        app.otherElements.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(app.buttons["Haritayı sığdır"].waitForExistence(timeout: 5))
        snap("close")
        app.buttons["Haritayı sığdır"].tap()
        app.buttons["Adım adım kur"].tap()
        snap("setup")
    }

    /// The land neither stretches at its ends nor moves under the stops while the title shrinks.
    func testTheLandHoldsStill() {
        launch(samples: 10)
        let first = app.buttons["game.island"], second = app.buttons["game.flip7"], third = app.buttons["game.harmonies"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let steps = [second.frame.minY - first.frame.minY, third.frame.minY - second.frame.minY], top = first.frame.minY
        snap("games-top")
        app.swipeDown()
        XCTAssertEqual(first.frame.minY, top, accuracy: 1)
        // A little way first, with the title half gone, then to the end.
        for reach in [0.62, 0.5, 0.2, 0.2] {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: reach)))
            XCTAssertEqual(second.frame.minY - first.frame.minY, steps[0], accuracy: 0.5)
            XCTAssertEqual(third.frame.minY - second.frame.minY, steps[1], accuracy: 0.5)
        }
        let end = third.frame.minY
        snap("games-end")
        app.swipeUp()
        XCTAssertEqual(third.frame.minY, end, accuracy: 1)
        // The large title comes back with the top of the page.
        app.swipeDown()
        app.swipeDown()
        XCTAssertEqual(first.frame.minY, top, accuracy: 1)
        snap("games-top-again")

        app.tabBars.buttons["Anılar"].tap()
        for _ in 0..<7 { app.swipeUp(velocity: .fast) }
        snap("memories-end")
        for _ in 0..<7 { app.swipeDown(velocity: .fast) }
        snap("memories-top-again")
    }
}
