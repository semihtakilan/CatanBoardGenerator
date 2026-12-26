import XCTest

/// Takes the App Store's screenshots: fills a fresh install with a group of players and
/// a few game nights, then pictures the screens the listing shows.
///
/// It is skipped in an ordinary test run. To take the pictures, start from a fresh
/// install on a 6.9-inch iPhone simulator and say which language and where to put them:
///
///     TEST_RUNNER_STORE_SHOTS=en TEST_RUNNER_SHOTS_DIR=/path/to/AppStore/screenshots/en-US \
///       xcodebuild test … -only-testing:CatanBoardGeneratorUITests/StoreScreenshots
///
/// `STORE_SHOTS` is `en` or `tr`. AppStore/README.md has the whole recipe.
final class StoreScreenshots: XCTestCase {
    private var app: XCUIApplication!
    private var turkish = false
    private var shot = 0

    /// The English text, or its Turkish, as the app shows it.
    private func t(_ english: String, _ turkishText: String) -> String { turkish ? turkishText : english }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        shot += 1
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%02d-%@.png", shot, name))
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
    }

    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    private func expect(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "missing: \(element)", file: file, line: line)
    }

    private func addPlayer(_ name: String, first: Bool) {
        app.buttons[first ? t("Add the first player", "İlk oyuncuyu ekle") : t("Add a new player", "Yeni oyuncu ekle")].tap()
        let field = app.textFields[t("Player's name", "Oyuncunun adı")]
        expect(field)
        field.tap()
        field.typeText(name)
        app.buttons[t("Save player", "Oyuncuyu kaydet")].tap()
        expect(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ". \(name): ")).firstMatch)
    }

    /// Records a game on tonight's island: everyone on the roster played, `winner` won.
    private func addMemory(winner: String, title: String, first: Bool) {
        tab(t("Memories", "Anılar")).tap()
        app.buttons[first ? t("Add the first memory", "İlk anıyı ekle") : t("Add a new memory", "Yeni anı ekle")].tap()
        let crown = app.buttons[t("Winner: \(winner)", "Kazanan: \(winner)")]
        expect(crown)
        crown.tap()
        if !title.isEmpty {
            let field = app.textFields[t("Give this game a name (optional)", "Bu oyuna bir isim ver (isteğe bağlı)")]
            field.tap()
            field.typeText(title)
        }
        app.buttons[t("Save", "Kaydet")].tap()
        expect(app.navigationBars[t("Memories", "Anılar")])
    }

    /// To tonight's island, from wherever the app is: it is a card on the games tab.
    private func openIsland() {
        tab(t("Games", "Oyunlar")).tap()
        let card = app.buttons["game.island"]
        if card.waitForExistence(timeout: 2) { card.tap() }
        let last = app.buttons["island.last"], build = app.buttons["island.build"]
        if build.waitForExistence(timeout: 2) { (last.exists ? last : build).tap() }
        expect(app.staticTexts[t("Tonight's island", "Bu akşamın adası")])
    }

    private func shuffle() {
        openIsland()
        app.buttons[t("Shuffle", "Karıştır")].tap()
        Thread.sleep(forTimeInterval: 0.6)
    }

    func testStoreScreenshots() throws {
        let language = ProcessInfo.processInfo.environment["STORE_SHOTS"] ?? ""
        try XCTSkipUnless(["en", "tr"].contains(language), "Only for taking the App Store's screenshots: set STORE_SHOTS to en or tr.")
        turkish = language == "tr"
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", turkish ? "tr_TR" : "en_US"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        // The drawn world stands still, so the screen comes to rest.
        app.launchEnvironment["STILL_WORLD"] = "1"
        app.launch()
        openIsland()

        // A group of four.
        tab(t("Players", "Oyuncular")).tap()
        for (index, name) in ["Deniz", "Selin", "Kerem", "Elif"].enumerated() {
            addPlayer(name, first: index == 0)
        }

        // Five game nights, each on its own island.
        openIsland()
        app.buttons[t("Island settings", "Ada ayarları")].tap()
        app.buttons[t("Classic", "Klasik")].tap()
        app.buttons[t("Done", "Bitti")].tap()
        Thread.sleep(forTimeInterval: 0.8)
        let nights: [(winner: String, title: String)] = [
            ("Selin", ""),
            ("Deniz", t("A comeback from last place", "Sondan gelip kazandı")),
            ("Kerem", ""),
            ("Deniz", ""),
            ("Deniz", t("Won by a single point", "Tek puanla kazandı")),
        ]
        for (index, night) in nights.enumerated() {
            shuffle()
            addMemory(winner: night.winner, title: night.title, first: index == 0)
        }

        // Tonight's island, in the classic look.
        shuffle()
        snap("board")

        // Its balance.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Balance score", "Denge puanı"))).firstMatch.tap()
        expect(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", t("Spiral layout", "Spiral dizilim"))).firstMatch)
        snap("balance")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        Thread.sleep(forTimeInterval: 0.8)

        // The setup, a few tiles in, with the printed set.
        app.buttons[t("Island settings", "Ada ayarları")].tap()
        app.buttons[t("3D set", "3D set")].tap()
        app.buttons[t("Done", "Bitti")].tap()
        Thread.sleep(forTimeInterval: 0.8)
        app.buttons[t("Set up step by step", "Adım adım kur")].tap()
        for _ in 0..<6 { app.buttons[t("Next", "Sonraki")].tap() }
        snap("setup")
        app.buttons[t("Leave the setup", "Kurulumdan çık")].tap()

        tab(t("Memories", "Anılar")).tap()
        expect(app.navigationBars[t("Memories", "Anılar")])
        snap("memories")

        tab(t("Players", "Oyuncular")).tap()
        expect(app.navigationBars[t("Players", "Oyuncular")])
        snap("players")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1. Deniz: ")).firstMatch.tap()
        expect(app.staticTexts[t("Leads the standings", "Sıralamanın lideri")])
        snap("player")
        app.navigationBars.buttons.firstMatch.tap()

        // The larger island, with the printed set.
        openIsland()
        app.buttons[t("Island settings", "Ada ayarları")].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("5–6 extension", "5–6 genişleme"))).firstMatch.tap()
        app.buttons[t("Build with these settings", "Bu ayarlarla yeni ada kur")].tap()
        Thread.sleep(forTimeInterval: 1)
        snap("board-3d")
    }
}
