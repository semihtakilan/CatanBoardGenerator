import XCTest

/// Takes the App Store's screenshots: a table of four with a few game nights behind them,
/// then the screens the listing shows.
///
/// It is skipped in an ordinary test run. To take the pictures, say which language, where
/// to put them and where the photos of the game nights are:
///
///     TEST_RUNNER_STORE_SHOTS=en TEST_RUNNER_SHOTS_DIR=/path/to/AppStore/screenshots/en-US \
///       TEST_RUNNER_SAMPLE_PHOTOS=/path/to/AppStore/screenshots/photos \
///       xcodebuild test … -only-testing:CatanBoardGeneratorUITests/StoreScreenshots
///
/// `STORE_SHOTS` is `en` or `tr`. AppStore/README.md has the whole recipe.
///
/// No other game's name may be read in the store's pictures: the nights carry names the
/// group gave them, and the screens are the ones without a game's name in the title.
final class StoreScreenshots: XCTestCase {
    private var app: XCUIApplication!
    private var language = ""

    /// The English text, or its Turkish, as the app shows it.
    private func t(_ english: String, _ turkish: String) -> String { language == "tr" ? turkish : english }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func expect(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "missing: \(element)", file: file, line: line)
    }

    /// The app opens on the list of games, whatever was on screen when it was closed.
    private func launch(fresh: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", t("en_US", "tr_TR")]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        // The drawn world stands still, so the screen comes to rest.
        app.launchEnvironment["STILL_WORLD"] = "1"
        if fresh {
            app.launchEnvironment["FRESH_START"] = "1"
            app.launchEnvironment["SAMPLE_MEMORIES"] = "8"
            app.launchEnvironment["SAMPLE_PHOTOS"] = ProcessInfo.processInfo.environment["SAMPLE_PHOTOS"] ?? ""
            app.launchEnvironment["SAMPLE_NAMES"] = "Deniz|Selin|Kerem|Elif"
            app.launchEnvironment["SAMPLE_GAMES"] = t("Island night|Card night", "Ada gecesi|Kart gecesi")
            app.launchEnvironment["SAMPLE_NOTES"] = t("Won by a single point|Seven in a row", "Tek puanla kazandı|Yedi kart üst üste")
        }
        app.launch()
    }

    /// Opens one of the games on the list and starts it with everyone at the table.
    private func start(_ card: String, _ begin: String) {
        launch()
        let game = app.buttons[card]
        expect(game)
        if !game.isHittable { app.swipeUp() }
        game.tap()
        expect(app.buttons[begin])
        for name in ["Deniz", "Selin", "Kerem", "Elif"] {
            let seat = app.buttons[t("Playing: \(name)", "Oynayan: \(name)")]
            expect(seat)
            if !seat.isSelected { seat.tap() }
        }
        app.buttons[begin].tap()
        expect(app.buttons["seat.0"])
        app.buttons["seat.0"].tap()
    }

    func testStoreScreenshots() throws {
        language = ProcessInfo.processInfo.environment["STORE_SHOTS"] ?? ""
        try XCTSkipUnless(["en", "tr"].contains(language), "Only for taking the App Store's screenshots: set STORE_SHOTS to en or tr.")
        continueAfterFailure = false

        launch(fresh: true)
        app.tabBars.buttons[t("Memories", "Anılar")].tap()
        expect(app.buttons["memory"].firstMatch)
        snap("04-memories")
        app.tabBars.buttons[t("Players", "Oyuncular")].tap()
        expect(app.navigationBars[t("Players", "Oyuncular")])
        snap("05-players")

        // Tonight's island.
        launch()
        expect(app.buttons["game.island"])
        app.buttons["game.island"].tap()
        expect(app.buttons["island.build"])
        app.buttons["island.build"].tap()
        expect(app.staticTexts[t("Tonight's island", "Bu akşamın adası")])
        snap("01-board")

        // A hand of cards: seven different numbers, doubled.
        start("game.flip7", t("Start counting", "Saymaya başla"))
        expect(app.buttons["card.1"])
        for number in [1, 3, 5, 8, 9, 11, 12] { app.buttons["card.\(number)"].tap() }
        app.buttons["extra.double"].tap()
        snap("02-hand")

        // A score sheet, half filled.
        start("game.harmonies", t("Start scoring", "Puanlamaya başla"))
        expect(app.buttons["trees.plus"])
        for (piece, times) in [("bushes", 1), ("trees", 2), ("tallTrees", 2), ("mountain2", 2)] {
            for _ in 0..<times { app.buttons["\(piece).plus"].tap() }
        }
        snap("03-sheet")
    }
}
