import XCTest

/// What was entered is not lost without a word, and nothing is chosen for you that you
/// would have to notice to put right.
final class TrustTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(memories: Int = 6) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment = ["UPDATE_CHECK": "off", "STILL_WORLD": "1", "FRESH_START": "1", "SAMPLE_MEMORIES": "\(memories)"]
        if let folder = ProcessInfo.processInfo.environment["SAMPLE_PHOTOS"] { app.launchEnvironment["SAMPLE_PHOTOS"] = folder }
        app.launch()
    }

    private func look(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] else { return }
        Thread.sleep(forTimeInterval: 0.5)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("trust-\(name).png"))
    }

    private func tap(_ element: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element)", line: line)
        element.tap()
    }

    /// A tap that brings the element into view first: on a small phone the button is lower down.
    private func start(_ game: String, _ button: String) {
        tap(app.buttons["game.\(game)"])
        XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 5))
        for _ in 0..<3 where !app.buttons[button].isHittable { app.swipeUp() }
        app.buttons[button].tap()
    }

    private func pullDown() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.125))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        Thread.sleep(forTimeInterval: 0.8)
    }

    func testAHalfFilledSheetIsNotLost() {
        launch()
        start("harmonies", "Puanlamaya başla")
        tap(app.buttons["seat.0"])
        for _ in 0..<4 { tap(app.buttons["tallTrees.plus"]) }
        pullDown()
        XCTAssertTrue(app.buttons["sheet.close"].isHittable, "pulled down, the sheet stays")
        XCTAssertTrue(app.staticTexts["sheet.points"].label.contains("28"))
        for _ in 0..<3 where !app.buttons["card.pick.18"].exists || !app.buttons["card.pick.18"].isHittable { app.swipeUp() }
        for number in [2, 10, 18] {
            let size = app.buttons["card.pick.\(number)"].frame
            XCTAssertGreaterThanOrEqual(size.width, 42)
            XCTAssertGreaterThanOrEqual(size.height, 44)
        }
        look("kagit")
        tap(app.buttons["Vazgeç"])
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 3))
        look("sor")
        app.alerts.buttons["Düzenlemeye dön"].tap()
        XCTAssertTrue(app.staticTexts["sheet.points"].label.contains("28"))
        tap(app.buttons["Vazgeç"])
        app.alerts.buttons["Çık"].tap()
        XCTAssertTrue(app.buttons["seat.0"].waitForExistence(timeout: 3))
        // With nothing entered there is nothing to ask about.
        app.buttons["seat.0"].tap()
        tap(app.buttons["Vazgeç"])
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 1))
    }

    func testABustTakenBackBringsTheCardsBack() {
        launch()
        start("flip7", "Saymaya başla")
        XCTAssertTrue(app.staticTexts["Kartlarını girmek için bir oyuncuya dokun."].waitForExistence(timeout: 3))
        tap(app.buttons["seat.0"])
        for number in [3, 7, 12] { tap(app.buttons["card.\(number)"]) }
        pullDown()
        let points = app.staticTexts["hand.points"]
        XCTAssertTrue(points.label.contains("22"), "pulled down, the hand stays")
        tap(app.buttons["hand.bust"])
        XCTAssertTrue(points.label.hasPrefix("0"))
        tap(app.buttons["hand.bust"])
        XCTAssertTrue(points.label.contains("22"))
        tap(app.buttons["hand.bust"])
        // A card tapped after the bust joins those from before it.
        tap(app.buttons["card.5"])
        XCTAssertTrue(points.label.contains("27"))
        look("el")
        XCTAssertEqual(app.buttons["hand.close"].label, "Kaydet")
        tap(app.buttons["hand.close"])
        tap(app.buttons["Turu bitir"])
        XCTAssertTrue(app.staticTexts["2. tur"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Kartlarını girmek için bir oyuncuya dokun."].exists, "said in the first round only")
        look("tur2")
    }

    /// The island is chosen before it is built, and the last one stays in reach.
    func testTheIslandIsChosenFirst() {
        launch(memories: 0)
        let card = app.buttons["game.island"], last = app.buttons["island.last"], build = app.buttons["island.build"]
        let small = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Temel oyun'")).firstMatch
        let large = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '5–6'")).firstMatch
        tap(card)
        XCTAssertTrue(build.waitForExistence(timeout: 5))
        XCTAssertTrue(small.isSelected)
        XCTAssertFalse(last.exists, "nothing was built yet")
        look("secim")
        large.tap()
        build.tap()
        XCTAssertTrue(app.staticTexts["5–6 oyuncu · Dengeli"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Geri al"].exists, "a new evening is not a shuffle")
        look("secilen-ada")

        // Back through the choices to the games. Next time the small box is chosen again, and
        // the island of before is there to look at.
        tap(app.buttons["Seçimlere dön"])
        XCTAssertTrue(large.waitForExistence(timeout: 3))
        XCTAssertTrue(large.isSelected)
        tap(app.navigationBars.buttons["Oyunlar"].firstMatch)
        tap(card)
        XCTAssertTrue(last.waitForExistence(timeout: 3))
        XCTAssertTrue(small.isSelected)
        XCTAssertTrue(last.label.contains("5–6 oyuncu"), last.label)
        look("son-ada")
        last.tap()

        // A setup left half way is gone on with, without choosing anything.
        tap(app.buttons["Adım adım kur"])
        tap(app.buttons["Sonraki"])
        tap(app.buttons["Kurulumdan çık"])
        tap(app.buttons["Seçimlere dön"])
        XCTAssertTrue(last.waitForExistence(timeout: 3))
        XCTAssertTrue(last.label.contains("Kurulum sürüyor"), last.label)
        build.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 3), "the setup under way is asked about")
        app.alerts.buttons["Bu ada kalsın"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 3))
        tap(app.navigationBars.buttons["Oyunlar"].firstMatch)
        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertTrue(card.label.contains("Kurulum sürüyor"), card.label)
        look("suruyor")
        card.tap()
        tap(app.buttons["Devam et"])
        tap(app.buttons["Kurulumdan çık"])
        tap(app.buttons["Oyunlara dön"])
        XCTAssertTrue(card.waitForExistence(timeout: 3))
    }

    func testTheSettingsSayWhatClosingThemDoes() {
        launch()
        tap(app.buttons["game.island"])
        tap(app.buttons["island.build"])
        tap(app.buttons["Ada ayarları"])
        let close = app.buttons["settings.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        XCTAssertEqual(close.label, "Bitti")
        app.buttons["Klasik"].tap()
        XCTAssertEqual(close.label, "Bitti", "the look has already changed")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '5–6'")).firstMatch.tap()
        XCTAssertEqual(close.label, "Vazgeç")
        look("ayar")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Temel oyun'")).firstMatch.tap()
        XCTAssertEqual(close.label, "Bitti")
        close.tap()

        tap(app.buttons["Adım adım kur"])
        tap(app.buttons["Sıra sıra"])
        for _ in 0..<5 { tap(app.buttons["Sonraki"]) }
        XCTAssertFalse(app.buttons["Sıra sıra"].waitForExistence(timeout: 1), "the tokens have no rows")
        look("pullar")
        tap(app.buttons["Geri"])
        XCTAssertTrue(app.buttons["Sıra sıra"].waitForExistence(timeout: 2))
        for _ in 0..<2 { tap(app.buttons["Sonraki"]) }
        tap(app.buttons["Bitti"])
        tap(app.buttons["Anı ekle"])
        // The island that was just set up comes along.
        let board = app.switches.firstMatch
        XCTAssertTrue(board.waitForExistence(timeout: 3))
        XCTAssertEqual(board.value as? String, "1")
    }

    func testANewMemoryFollowsTheFilter() {
        launch(memories: 24)
        tap(app.tabBars.buttons["Anılar"])
        for slug in ["all", "catan", "flip7", "harmonies"] {
            let chip = app.buttons["pick.\(slug)"]
            XCTAssertTrue(chip.waitForExistence(timeout: 3))
            XCTAssertTrue(app.windows.firstMatch.frame.contains(chip.frame), "\(slug) is on the screen")
        }
        look("suzgec")
        app.buttons["pick.flip7"].tap()
        tap(app.buttons["Yeni anı ekle"])
        let save = app.buttons["Kaydet"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons.matching(identifier: "pick.flip7").allElementsBoundByIndex.allSatisfy(\.isSelected))
        // About another game after all: no island was built, so there is none to attach.
        app.buttons.matching(identifier: "pick.catan").allElementsBoundByIndex.first(where: \.isHittable)?.tap()
        XCTAssertFalse(app.switches.firstMatch.exists)
        app.buttons.matching(NSPredicate(format: "label == 'Kuzey'")).allElementsBoundByIndex.last(where: \.isHittable)?.tap()
        XCTAssertTrue(save.isEnabled)
        save.tap()
        // Saved under another game than the one looked at, it is there to see all the same.
        XCTAssertTrue(app.buttons["pick.all"].waitForExistence(timeout: 3))
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: app.buttons["pick.all"])
        waitForExpectations(timeout: 3)
        look("yeni-ani")
        app.tabBars.buttons["Oyuncular"].tap()
        XCTAssertTrue(app.windows.firstMatch.frame.contains(app.buttons["pick.harmonies"].firstMatch.frame))
        look("oyuncular")
    }

    func testLongNamesAndTheTitle() {
        launch(memories: 0)
        tap(app.buttons["game.flip7"])
        for name in ["Kuzey", "Güney", "Alexandrina", "Muhammed Ali"] {
            let field = app.textFields.firstMatch
            if !field.exists { tap(app.buttons["Oyuncu ekle"]) }
            tap(field)
            field.typeText(name + "\n")
        }
        look("adlar")
        for _ in 0..<3 where !app.buttons["Saymaya başla"].isHittable { app.swipeUp() }
        app.buttons["Saymaya başla"].tap()
        tap(app.buttons["seat.0"])
        tap(app.buttons["card.9"])
        tap(app.buttons["hand.close"])
        tap(app.buttons["Turu bitir"])
        app.swipeUp()
        look("tablo")
        for _ in 0..<2 { app.swipeDown() }
        // Pulled up a little at a time, the title never lies on the way back.
        for step in 1...3 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.575)), withVelocity: .slow, thenHoldForDuration: 0.3)
            look("baslik-\(step)")
        }
    }
}
