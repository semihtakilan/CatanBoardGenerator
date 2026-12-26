import XCTest

/// Large words, one game's memories, and what the sign in the grass says about the app.
final class ComfortTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() { continueAfterFailure = false }

    private func launch(samples: Int, type: String? = nil) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        if let type { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + type] }
        app.launchEnvironment = ["UPDATE_CHECK": "off", "STILL_WORLD": "1", "FRESH_START": "1", "SAMPLE_MEMORIES": "\(samples)"]
        app.launch()
    }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try? image.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "comfort-%02d-%@.png", shot, name)))
        }
    }

    /// Taps something that must be on the screen and in reach, after scrolling to it if need be.
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "missing: \(element)", file: file, line: line)
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "out of reach: \(element)", file: file, line: line)
        element.tap()
    }

    private func back(to title: String) { tap(app.navigationBars.buttons[title].firstMatch) }

    /// With very large words every tool can still be used from end to end.
    func testVeryLargeWords() {
        launch(samples: 5, type: "AccessibilityXL")
        tap(app.buttons["game.island"])
        snap("choices")
        tap(app.buttons["island.build"])
        tap(app.buttons["Ada ayarları"])
        snap("settings")
        tap(app.buttons["Bitti"])
        tap(app.buttons["Adım adım kur"])
        tap(app.buttons["Sonraki"])
        snap("setup")
        tap(app.buttons["Kurulumdan çık"])
        tap(app.buttons["Seçimlere dön"])
        tap(app.navigationBars.buttons["Oyunlar"].firstMatch)

        tap(app.buttons["game.flip7"])
        tap(app.buttons["Saymaya başla"])
        tap(app.buttons["seat.0"])
        tap(app.buttons["card.7"])
        tap(app.buttons["hand.bust"])
        snap("hand")
        tap(app.buttons["hand.close"])
        tap(app.buttons["Turu bitir"])
        snap("round")
        back(to: "Oyunlar")

        tap(app.tabBars.buttons["Oyuncular"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1. '")).firstMatch)
        XCTAssertTrue(app.buttons["Düzenle"].waitForExistence(timeout: 5))
        snap("player")
    }

    /// The words really are larger, not only allowed to be.
    func testWordsFollowTheTextSize() {
        launch(samples: 1)
        tap(app.tabBars.buttons["Oyuncular"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1. '")).firstMatch)
        let label = app.staticTexts["OYUNLARI"].exists ? app.staticTexts["OYUNLARI"] : app.staticTexts["Oyunları"]
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        let height = label.frame.height
        launch(samples: 1, type: "AccessibilityXL")
        tap(app.tabBars.buttons["Oyuncular"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1. '")).firstMatch)
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(label.frame.height, height * 1.6)
    }

    /// One game's memories: only that game's, each where it hung before.
    func testOneGamesMemories() {
        launch(samples: 10)
        tap(app.tabBars.buttons["Anılar"])
        XCTAssertTrue(app.staticTexts["Kuzey kazandı"].waitForExistence(timeout: 5))
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Flip 7, '")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        tap(app.buttons["pick.flip7"])
        // The newest of them now hangs large at the top.
        XCTAssertTrue(app.staticTexts["Güney kazandı"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Catan, '")).count, 0)
        snap("one-game")
        tap(app.buttons["pick.all"])
        XCTAssertTrue(app.staticTexts["Kuzey kazandı"].waitForExistence(timeout: 5))
    }

    /// Below the line where a year ends, the trunk says which one begins.
    func testAYearIsSaidOnTheTrunk() {
        launch(samples: 60)
        tap(app.tabBars.buttons["Anılar"])
        XCTAssertTrue(app.staticTexts["Anılar"].waitForExistence(timeout: 5))
        let before = Calendar.current.component(.year, from: Date()) - 1
        let plate = app.staticTexts["\(before)"]
        for _ in 0..<25 where !plate.exists { app.swipeUp() }
        XCTAssertTrue(plate.exists)
        snap("year")
    }

    func testTheSignInTheGrass() {
        launch(samples: 0)
        XCTAssertTrue(app.buttons["game.island"].waitForExistence(timeout: 5))
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sürüm '")).firstMatch.waitForExistence(timeout: 5))
        for name in ["Gizlilik", "Bize yaz"] {
            let link = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
            XCTAssertTrue(link.exists, name)
            XCTAssertTrue(link.isHittable, name)
        }
        snap("sign")
    }
}
