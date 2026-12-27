import XCTest

/// Walks through the app the way a game night does: build an island, set it up,
/// record who won, look the memory up again.
///
/// The tests share the app's saved data and run in the order of their numbers. The
/// first one empties the phone as it starts, so whatever ran before leaves no trace.
///
/// The journey is walked in Turkish, whatever the simulator's language; the later tests
/// look at the dark appearance, at English and at the offer of an update.
final class JourneyTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
        launch(fresh: name.contains("test1GameNight"))
    }

    /// Starts the app in a language. `storeVersion` is the version the App Store is said
    /// to have ("off": none), so no test waits on the network.
    private func launch(language: String = "tr", storeVersion: String = "off", fresh: Bool = false, updatePause: Int? = nil) {
        app = XCUIApplication()
        if let updatePause { app.launchEnvironment["UPDATE_PAUSE"] = "\(updatePause)" }
        if fresh { app.launchEnvironment["FRESH_START"] = "1" }
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "tr" ? "tr_TR" : "en_US"]
        app.launchEnvironment["UPDATE_CHECK"] = storeVersion
        // The drawn world stands still, so the screen comes to rest.
        app.launchEnvironment["STILL_WORLD"] = "1"
        app.launch()
        // Only this start empties the phone: the test opens the app again later.
        app.launchEnvironment["FRESH_START"] = nil
    }

    // MARK: Helpers

    /// The app opens on the list of games. From there to the last island, or to a new one
    /// where there is none yet; a setup left half way opens by itself.
    private func openIsland(_ title: String = "Bu akşamın adası") {
        let card = app.buttons["game.island"]
        expect(card)
        card.tap()
        let last = app.buttons["island.last"], build = app.buttons["island.build"]
        if build.waitForExistence(timeout: 2) { (last.exists ? last : build).tap() }
        expect(text(title))
    }

    private func snap(_ name: String) {
        // Let any animation finish, so the picture shows the screen at rest.
        Thread.sleep(forTimeInterval: 0.7)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%02d-%@.png", shot, name))
            try? image.pngRepresentation.write(to: url)
        }
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label] }

    /// How bright the background on screen is, from 0 (black) to 1 (white): the app's
    /// paper is near 0.9, its dark table near 0.1.
    private func backgroundBrightness() -> CGFloat {
        guard let screen = XCUIScreen.main.screenshot().image.cgImage else { return -1 }
        // A spot at the left edge, below the title: nothing is drawn there.
        let spot = CGRect(x: 6, y: screen.height / 6, width: 1, height: 1)
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let crop = screen.cropping(to: spot),
              let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return -1 }
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (CGFloat(pixel[0]) + CGFloat(pixel[1]) + CGFloat(pixel[2])) / (3 * 255)
    }

    /// The system's back button, wherever this system puts it and whatever it calls it.
    private func goBack() {
        let byIdentifier = app.buttons["BackButton"]
        if byIdentifier.exists {
            byIdentifier.tap()
        } else {
            app.buttons.matching(NSPredicate(format: "label IN {'Anılar', 'Oyuncular', 'Geri', 'Memories', 'Players', 'Back'}")).firstMatch.tap()
        }
    }

    /// A tab, wherever this device puts its tabs (a bar at the bottom, or elsewhere).
    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    /// Anything on screen with exactly this label, whatever kind of element it is.
    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Empties the player form's name field and types a new name.
    private func retype(_ field: XCUIElement, _ name: String) {
        // Tapped at its right end, so the cursor is after the last letter.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + name)
    }

    /// A section's small heading. It is shown in capitals; what it reports may be either.
    private func heading(_ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
    }

    private func button(startingWith label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func expect(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message.isEmpty ? "missing: \(element)" : message, file: file, line: line)
    }

    /// How many memories hang between the trees.
    private func expectMemories(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let cards = app.buttons.matching(identifier: "memory")
        let right = expectation(for: NSPredicate(format: "count == %d", count), evaluatedWith: cards)
        wait(for: [right], timeout: 5)
    }

    private func expectGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        wait(for: [gone], timeout: 5)
    }

    /// Builds a new island from the board's settings sheet with this box.
    private func buildIsland(_ pack: String) {
        app.buttons["Ada ayarları"].tap()
        expect(text("Ada ayarları"))
        button(startingWith: pack).tap()
        app.buttons["Bu ayarlarla yeni ada kur"].tap()
        // A setup under way is asked about first.
        if app.alerts.firstMatch.waitForExistence(timeout: 1) { app.buttons["Yeni ada"].tap() }
        expectGone(text("Ada ayarları"))
    }

    /// Changes the look in the island's settings; the island stays.
    private func choose(_ look: String) {
        app.buttons["Ada ayarları"].tap()
        expect(text("Ada ayarları"))
        app.buttons[look].tap()
        app.buttons["Bitti"].tap()
        expectGone(text("Ada ayarları"))
    }

    /// The island picture on the board screen.
    private func board() -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Ada haritası. 1. sıra: '")).firstMatch
    }

    /// Closes a sheet by tapping the dimmed screen above it, the way a thumb would.
    private func closeSheet(showing element: XCUIElement) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        if XCTWaiter().wait(for: [gone], timeout: 2) != .completed {
            app.swipeDown(velocity: .fast)
        }
        expectGone(element)
    }

    /// Deletes the memory on screen. A tap that lands while an earlier alert is still
    /// closing can be swallowed, so the question is waited for and asked again if need be.
    private func deleteOpenMemory() {
        let confirm = app.buttons["Sil"]
        app.buttons["Anıyı sil"].tap()
        if !confirm.waitForExistence(timeout: 3) { app.buttons["Anıyı sil"].tap() }
        expect(confirm)
        confirm.tap()
    }

    // MARK: The journey

    func test1GameNight() {
        // A new phone opens on the list of games: one card for each game's tool.
        expect(app.navigationBars["Oyunlar"])
        expect(app.buttons["game.flip7"])
        let islandCard = app.buttons["game.island"]
        expect(islandCard)
        XCTAssertTrue(islandCard.label.contains("Catan"), islandCard.label)
        snap("oyunlar")

        // The island's card opens the choices, and the island is built from them, with the
        // tabs below it. Back leads through the choices to the list; the last island is kept.
        islandCard.tap()
        expect(app.buttons["island.build"])
        XCTAssertFalse(app.buttons["island.last"].exists)
        snap("ada-secimi")
        app.buttons["island.build"].tap()
        expect(text("Bu akşamın adası"))
        app.buttons["Seçimlere dön"].tap()
        app.navigationBars.buttons["Oyunlar"].firstMatch.tap()
        expect(islandCard)
        XCTAssertTrue(islandCard.label.contains("Temel · Dengeli"), islandCard.label)
        openIsland()
        expect(text("Temel · Dengeli"))
        expect(app.tabBars.buttons["Anılar"])
        snap("acilis")

        // The settings open in a sheet. Random mode locks the balance rule; balanced mode
        // gives it back.
        let islandSettings = app.buttons["Ada ayarları"]
        islandSettings.tap()
        expect(text("Ada ayarları"))
        let rule = app.switches["Aynı kaynaklar kümelenmesin"]
        expect(rule)
        XCTAssertEqual(rule.value as? String, "1")
        app.buttons["Rastgele"].tap()
        XCTAssertFalse(rule.isEnabled)
        XCTAssertEqual(rule.value as? String, "0")
        expect(text("Kural yok, tamamen şans. Kaos sevenlere."))
        app.buttons["Dengeli"].tap()
        XCTAssertTrue(rule.isEnabled)
        XCTAssertEqual(rule.value as? String, "1")
        XCTAssertTrue(app.switches["Limanları da karıştır"].isEnabled)

        // The 5–6 player box: 30 tiles, then the tokens, then the ports.
        button(startingWith: "5–6 genişleme").tap()
        snap("ada-ayarlari")
        app.buttons["Bu ayarlarla yeni ada kur"].tap()
        expectGone(text("Ada ayarları"))
        expect(text("5–6 oyuncu · Dengeli"))
        snap("tahta-genisleme-3d")
        app.buttons["Adım adım kur"].tap()
        expect(text("ADIM 1 / 32"))
        expectGone(app.tabBars.buttons["Anılar"])
        app.buttons["Vazgeç"].tap()
        expect(app.tabBars.buttons["Anılar"], "the tabs come back with the island at rest")

        // Closing the sheet without building keeps the island as it was.
        islandSettings.tap()
        expect(text("Ada ayarları"))
        button(startingWith: "Temel oyun").tap()
        closeSheet(showing: text("Ada ayarları"))
        expect(text("5–6 oyuncu · Dengeli"))

        // Back to the base game.
        buildIsland("Temel oyun")
        expect(text("Temel · Dengeli"))
        snap("tahta-temel-3d")

        // The balance score waits behind its button, so the island has the screen.
        XCTAssertFalse(text("Spiral dizilim · 6 ve 8 ayrı · Kümelenme düşük").exists)
        let score = button(startingWith: "Denge puanı")
        expect(score)
        XCTAssertTrue(score.label.hasSuffix("Çok dengeli"), score.label)
        score.tap()
        expect(text("Spiral dizilim · 6 ve 8 ayrı · Kümelenme düşük"))
        expect(text("Çok dengeli"))
        snap("tahta-denge")
        closeSheet(showing: text("Spiral dizilim · 6 ve 8 ayrı · Kümelenme düşük"))

        // Pinch to look closer and drag around; the fit button brings the whole island back.
        let fit = app.buttons["Haritayı sığdır"]
        XCTAssertFalse(fit.exists, "the whole island is in view to begin with")
        board().pinch(withScale: 2.6, velocity: 2)
        expect(fit)
        snap("tahta-yakin")
        board().swipeLeft()
        snap("tahta-yakin-kaydirildi")
        fit.tap()
        expectGone(fit)
        // A double-tap zooms in, and another fits it back.
        board().doubleTap()
        expect(fit)
        board().doubleTap()
        expectGone(fit)

        // Shuffle: a new island with the same settings. For a moment it can be taken back.
        let before = board().label
        app.buttons["Karıştır"].tap()
        wait(for: [expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: board())], timeout: 5)
        expect(text("Temel · Dengeli"))
        let undo = app.buttons["Geri al"]
        expect(undo)
        snap("tahta-geri-al")
        undo.tap()
        wait(for: [expectation(for: NSPredicate(format: "label == %@", before), evaluatedWith: board())], timeout: 5)
        expectGone(undo)
        app.buttons["Karıştır"].tap()
        expect(undo)
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: undo)], timeout: 14)
        XCTAssertEqual(app.buttons.matching(identifier: "Karıştır").count, 1)

        // The other look.
        choose("Klasik")
        snap("tahta-temel-klasik")
        choose("3D set")

        // Step-by-step setup: leave half way, come back, finish.
        app.buttons["Adım adım kur"].tap()
        expect(text("Adım adım kurulum"))
        expect(text("ADIM 1 / 21"))
        expect(text("1. sıra · soldan 1. yer"))
        for _ in 0..<8 { app.buttons["Sonraki"].tap() }
        expect(text("ADIM 9 / 21"))
        expect(text("3. sıra · soldan 2. yer"))
        snap("kurulum-adim-9")
        app.buttons["Geri"].tap()
        expect(text("ADIM 8 / 21"))
        app.buttons["Sonraki"].tap()
        app.buttons["Kurulumdan çık"].tap()
        expect(text("Bu akşamın adası"))
        app.buttons["Devam et"].tap()
        expect(text("ADIM 9 / 21"), "setup resumes where it was left")

        // With the setup under way, a new island is asked about first.
        app.buttons["Kurulumdan çık"].tap()
        app.buttons["Karıştır"].tap()
        expect(app.alerts["Yeni adayla baştan başlansın mı?"])
        snap("tahta-bastan-soru")
        app.buttons["Bu ada kalsın"].tap()
        expect(app.buttons["Devam et"])
        app.buttons["Karıştır"].tap()
        expect(app.alerts["Yeni adayla baştan başlansın mı?"])
        app.buttons["Yeni ada"].tap()
        expect(app.buttons["Adım adım kur"])
        undo.tap()
        expect(app.buttons["Devam et"], "the setup comes back with its island")

        // Row by row: the same place, a whole row at a time, and back again.
        app.buttons["Devam et"].tap()
        app.buttons["Sıra sıra"].tap()
        expect(text("ADIM 3 / 7"))
        expect(text("3. sıra"))
        snap("kurulum-sira")
        app.buttons["Geri"].tap()
        expect(text("2. sıra"))
        app.buttons["Sonraki"].tap()
        app.buttons["Sonraki"].tap()
        expect(text("ADIM 4 / 7"))
        app.buttons["Geri"].tap()
        app.buttons["Karo karo"].tap()
        expect(text("ADIM 8 / 21"), "the first tile of the row")
        app.buttons["Sonraki"].tap()
        expect(text("ADIM 9 / 21"))

        // Closing the app half way keeps the place: the app opens on the list of games, and
        // the card opens the same island, ready to go on.
        app.terminate()
        app.launch()
        expect(app.navigationBars["Oyunlar"])
        openIsland()
        expect(text("Temel · Dengeli"))
        expect(app.buttons["Devam et"])
        snap("acilis-yarim-kurulum")
        app.buttons["Devam et"].tap()
        expect(text("ADIM 9 / 21"))

        // After the last tile come the number tokens, all in one step: A first, along the spiral.
        for _ in 0..<10 { app.buttons["Sonraki"].tap() }
        expect(text("ADIM 19 / 21"))
        app.buttons["Sonraki"].tap()
        expect(text("ADIM 20 / 21"))
        expect(text("Sayı pulları"))
        expect(text("18 pul"))
        expect(text("A'dan başla, sarı yolu izle, harf sırasıyla diz. Çölü atla."))
        // The set's own order: A is 5, B is 2, C is 6 … R is 11.
        for token in ["A pulu: 5", "B pulu: 2", "C pulu: 6", "D pulu: 3", "E pulu: 8"] {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", token)).firstMatch.exists, token)
        }
        snap("kurulum-pullar")
        app.buttons["Sonraki"].tap()
        expect(text("Limanlar"))
        expect(text("Son adım"))
        snap("kurulum-limanlar")
        app.buttons["Bitti"].tap()
        expect(text("İyi oyunlar!"))
        expect(text("Ada hazır"))
        snap("ada-hazir")

        // First memory, straight from the finished setup. No players yet.
        app.buttons["Anı ekle"].tap()
        expect(text("Yeni anı"))
        expect(text("Kaydetmek için kazananı seç."))
        expect(text("Önce oynayanları seç."))
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        let name = app.textFields["Yeni oyuncunun adı"]
        expect(name, "an empty roster opens the name field by itself")
        name.tap()
        name.typeText("ışıl")
        app.buttons["Ekle"].tap()
        expect(app.buttons["Oynayan: Işıl"], "Turkish capital: ı becomes I, not İ")
        XCTAssertTrue(app.buttons["Oynayan: Işıl"].isSelected, "a new player is seated at the table")
        expect(app.buttons["Kazanan: Işıl"])
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled, "seated, but nobody has won yet")

        // A second player; typing an existing name again adds nobody.
        app.buttons["Oyuncu ekle"].tap()
        name.typeText("Deniz\n")
        expect(app.buttons["Oynayan: Deniz"])
        app.buttons["Oyuncu ekle"].tap()
        name.typeText("IŞIL\n")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Oynayan: Işıl'")).count, 1)

        // A third, who sits tonight's game out: only those at the table can win it.
        app.buttons["Oyuncu ekle"].tap()
        name.typeText("Kerem\n")
        expect(app.buttons["Kazanan: Kerem"])
        app.buttons["Oynayan: Kerem"].tap()
        expectGone(app.buttons["Kazanan: Kerem"])
        XCTAssertFalse(app.buttons["Oynayan: Kerem"].isSelected)

        // The winner; leaving the table takes the crown back.
        app.buttons["Kazanan: Deniz"].tap()
        XCTAssertTrue(app.buttons["Kaydet"].isEnabled)
        expectGone(text("Kaydetmek için kazananı seç."))
        app.buttons["Oynayan: Deniz"].tap()
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        app.buttons["Oynayan: Deniz"].tap()
        app.buttons["Kazanan: Deniz"].tap()
        XCTAssertTrue(app.buttons["Kazanan: Deniz"].isSelected)

        let title = app.textFields["Bu oyuna bir isim ver (isteğe bağlı)"]
        title.tap()
        title.typeText("Son turda en uzun yol")
        snap("yeni-ani")
        expect(text("Temel · Dengeli"), "tonight's island is offered")

        // Cancel with unsaved changes asks first.
        app.buttons["Vazgeç"].tap()
        expect(text("Kaydetmeden çıkılsın mı?"))
        snap("vazgec-onayi")
        app.buttons["Düzenlemeye dön"].tap()
        app.buttons["Kaydet"].tap()

        // Saved: we land on the memories.
        expect(app.navigationBars["Anılar"])
        expect(text("Son turda en uzun yol"))
        expectMemories(1)
        expect(text("Deniz"), "a title of its own does not hide who won")
        snap("anilar-tek")

        // Detail, and that night's board (read-only).
        text("Son turda en uzun yol").tap()
        expect(text("O akşamın tahtası"))
        expect(text("MASADAKİLER"))
        expect(element("Deniz, kazanan"))
        expect(element("Işıl"))
        XCTAssertFalse(element("Kerem").exists, "Kerem sat this one out")
        snap("ani-detayi")
        button(startingWith: "O akşamın tahtası").tap()
        expect(text("Temel · Dengeli"))
        XCTAssertFalse(app.buttons["Karıştır"].exists, "a past island cannot be reshuffled")
        expect(app.buttons["Adım adım kur"])
        snap("gecmis-tahta")
        app.buttons["Anıya dön"].tap()

        // Edit: change the winner.
        app.buttons["Düzenle"].tap()
        expect(text("Anıyı düzenle"))
        app.buttons["Vazgeç"].tap()
        expectGone(text("Anıyı düzenle"))
        XCTAssertFalse(text("Kaydetmeden çıkılsın mı?").exists, "nothing changed, so no question")
        app.buttons["Düzenle"].tap()
        XCTAssertTrue(app.buttons["Oynayan: Deniz"].isSelected)
        XCTAssertFalse(app.buttons["Oynayan: Kerem"].isSelected)
        app.buttons["Kazanan: Işıl"].tap()
        app.buttons["Kaydet"].tap()
        expect(text("Kazanan · Işıl"))
        expect(element("Işıl, kazanan"))
        goBack()
        expect(app.navigationBars["Anılar"])
        expect(text("Işıl"))

        // A second memory from the list, without a title or a board.
        app.buttons["Yeni anı ekle"].tap()
        // The table comes over from the game before: Işıl and Deniz, without Kerem.
        expect(app.buttons["Oynayan: Deniz"])
        XCTAssertTrue(app.buttons["Oynayan: Deniz"].isSelected)
        XCTAssertTrue(app.buttons["Oynayan: Işıl"].isSelected)
        XCTAssertFalse(app.buttons["Oynayan: Kerem"].isSelected)
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        app.buttons["Kazanan: Deniz"].tap()
        // Tapped at its right end, where the switch itself is: on some systems a tap on
        // the row's text does not flip it. A tap at a point does not scroll, so bring the
        // switch into view first.
        let attach = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'O akşamın tahtasını ekle'")).firstMatch
        expect(attach)
        if !attach.isHittable { app.swipeUp() }
        XCTAssertEqual(attach.value as? String, "0", "nobody set this island up tonight, so it is only offered")
        attach.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(attach.value as? String, "1", "it can be added")
        attach.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(attach.value as? String, "0", "the board is left out")
        app.buttons["Kaydet"].tap()
        expectMemories(2)
        snap("anilar-iki")

        // The players tab: everyone ranked, with their figures. Işıl and Deniz are level,
        // so both lead; Kerem has yet to play.
        tab("Oyuncular").tap()
        expect(app.navigationBars["Oyuncular"])
        expect(text("3 oyuncu"))
        expect(app.buttons["1. Işıl: 2 oyun, 1 galibiyet"])
        expect(app.buttons["1. Deniz: 2 oyun, 1 galibiyet"])
        expect(app.buttons["Kerem: 0 oyun, 0 galibiyet"])
        snap("oyuncular")

        // A player's page: their figures and their games, which open from here.
        app.buttons["1. Deniz: 2 oyun, 1 galibiyet"].tap()
        expect(text("Sıralamanın lideri"))
        expect(element("Oyun: 2"))
        expect(element("Galibiyet: 1"))
        expect(element("Kazanma oranı: %50"))
        expect(element("En uzun seri: 1"))
        expect(app.images["Fotoğraf eklenmedi"])
        expect(text("OYUNLARI"))
        snap("oyuncu-sayfasi")
        button(startingWith: "Deniz kazandı, ").tap()
        expect(text("MASADAKİLER"))
        expect(element("Deniz, kazanan"))
        goBack()
        expect(text("OYUNLARI"))

        // A name someone else has is refused; a new one renames them in every memory.
        app.buttons["Düzenle"].tap()
        expect(text("Oyuncuyu düzenle"))
        let playerName = app.textFields["Oyuncunun adı"]
        retype(playerName, "ışıl")
        expect(text("Bu isimde bir oyuncu zaten var."))
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        retype(playerName, "derin")
        expectGone(text("Bu isimde bir oyuncu zaten var."))
        app.buttons["Kaydet"].tap()
        expectGone(text("Oyuncuyu düzenle"))
        expect(text("Derin"))
        expect(element("Galibiyet: 1"), "the wins follow the new name")
        expect(button(startingWith: "Derin kazandı, "))
        goBack()
        expect(app.buttons["1. Derin: 2 oyun, 1 galibiyet"])

        // Kerem on a page of their own, then off the roster.
        app.buttons["Kerem: 0 oyun, 0 galibiyet"].tap()
        expect(text("Henüz oyun oynamadı"))
        expect(element("Kazanma oranı: –"))
        app.buttons["Oyuncuyu sil"].tap()
        expect(text("Kerem silinsin mi?"))
        snap("oyuncu-silme-onayi")
        app.buttons["Sil"].tap()
        expect(app.navigationBars["Oyuncular"])
        expect(text("2 oyuncu"))
        expectGone(app.buttons["Kerem: 0 oyun, 0 galibiyet"])

        // A player added here, by name alone.
        app.buttons["Yeni oyuncu ekle"].tap()
        expect(text("Yeni oyuncu"))
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        app.textFields["Oyuncunun adı"].tap()
        app.textFields["Oyuncunun adı"].typeText("selin")
        app.buttons["Oyuncuyu kaydet"].tap()
        expect(app.buttons["Selin: 0 oyun, 0 galibiyet"])
        expect(text("3 oyuncu"))

        // Everything is still there after a restart.
        app.terminate()
        app.launch()
        tab("Oyuncular").tap()
        expect(app.buttons["1. Derin: 2 oyun, 1 galibiyet"])
        expect(app.buttons["Selin: 0 oyun, 0 galibiyet"])
        tab("Anılar").tap()
        expectMemories(2)

        // Delete the newest; the other one takes its place.
        expect(text("Derin kazandı"))
        text("Derin kazandı").tap()
        XCTAssertFalse(text("O akşamın tahtası").exists)
        app.buttons["Anıyı sil"].tap()
        expect(text("Bu anı silinsin mi?"))
        snap("silme-onayi")
        app.buttons["Vazgeç"].tap()
        expect(app.buttons["Anıyı sil"])
        deleteOpenMemory()
        expect(app.navigationBars["Anılar"])
        expectMemories(1)
        expectGone(text("Derin kazandı"))
        expect(text("Son turda en uzun yol"))

        // Delete the last one: the empty state returns, the players stay.
        text("Son turda en uzun yol").tap()
        deleteOpenMemory()
        expect(text("Henüz anı yok"))
        snap("anilar-bos")
        app.buttons["İlk anıyı ekle"].tap()
        expect(app.buttons["Oynayan: Derin"], "the roster survives its memories")
        XCTAssertTrue(app.buttons["Oynayan: Selin"].isSelected, "with no game to copy, everyone is seated")
        app.buttons["Vazgeç"].tap()

        // With no games left, nobody leads.
        tab("Oyuncular").tap()
        expect(app.buttons["Işıl: 0 oyun, 0 galibiyet"])
    }

    /// Both looks draw an island of each size.
    func test3BothLooks() {
        openIsland()
        for pack in ["Temel oyun", "5–6 genişleme"] {
            expect(text("Bu akşamın adası"))
            buildIsland(pack)
            choose("3D set")
            snap("gorunum-3d")
            choose("Klasik")
            snap("gorunum-klasik")
            board().pinch(withScale: 3, velocity: 2)
            expect(app.buttons["Haritayı sığdır"])
            snap("gorunum-klasik-yakin")
            choose("3D set")
            expectGone(app.buttons["Haritayı sığdır"])
            snap("gorunum-3d-sigdi")
            choose("Klasik")
            XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Ada haritası. 1. sıra: '")).firstMatch.exists
                || app.images.matching(NSPredicate(format: "label BEGINSWITH 'Ada haritası. 1. sıra: '")).firstMatch.exists,
                "the board describes itself to VoiceOver")

            // The setup's three kinds of step, in both looks.
            func setUp() { (app.buttons["Devam et"].exists ? app.buttons["Devam et"] : app.buttons["Adım adım kur"]).tap() }
            /// The look is chosen in the settings: out of the setup, and back to the same step.
            func change(_ look: String) {
                app.buttons["Kurulumdan çık"].tap()
                choose(look)
                setUp()
            }
            setUp()
            for _ in 0..<3 { app.buttons["Sonraki"].tap() }
            snap("kurulum-karo-klasik")
            change("3D set")
            snap("kurulum-karo-3d")
            let tokens = text("Sayı pulları")
            var taps = 0
            while !tokens.exists && taps < 40 {
                app.buttons["Sonraki"].tap()
                taps += 1
            }
            expect(tokens)
            expect(text(pack == "Temel oyun" ? "18 pul" : "28 pul"))
            snap("kurulum-pullar-3d")
            change("Klasik")
            snap("kurulum-pullar-klasik")
            app.buttons["Sonraki"].tap()
            expect(text("Limanlar"))
            snap("kurulum-limanlar-klasik")
            change("3D set")
            snap("kurulum-limanlar-3d")
            app.buttons["Kurulumdan çık"].tap()
        }
    }

    /// A photo from the library ends up on the memory.
    func test2PhotoFromLibrary() {
        tab("Anılar").tap()
        let add = app.buttons["Yeni anı ekle"]
        expect(add)
        add.tap()
        expect(text("Yeni anı"))
        let name = app.textFields["Yeni oyuncunun adı"]
        // The button opens the field with the keyboard already in it. A tap then would aim
        // at where the field was before the form moved out of the keyboard's way, and hit a key.
        if name.exists {
            name.tap()
        } else {
            app.buttons["Oyuncu ekle"].tap()
            expect(name)
        }
        name.typeText("Mert\n")
        expect(app.buttons["Oynayan: Mert"])
        app.buttons["Kazanan: Mert"].tap()

        app.buttons["Galeriden seç"].tap()
        // The first time, the picker shows a privacy note with its own icon above the
        // photos, so ask for a photo by its label rather than for "the first image". The
        // system's picker speaks the app's language.
        let photo = app.scrollViews.images.matching(NSPredicate(format: "label BEGINSWITH 'Fotoğraf,' OR label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 15), "the photo library did not open")
        photo.tap()
        expect(app.buttons["Fotoğrafı kaldır"], "the chosen photo is shown in the form", timeout: 20)
        expect(app.images["Seçilen oyun fotoğrafı"])
        snap("yeni-ani-fotograf")

        // Remove it and pick again: the buttons come back.
        app.buttons["Fotoğrafı kaldır"].tap()
        expect(app.buttons["Galeriden seç"])
        app.buttons["Galeriden seç"].tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 15))
        photo.tap()
        expect(app.buttons["Fotoğrafı kaldır"], timeout: 20)

        app.buttons["Kaydet"].tap()
        expect(text("Mert kazandı"))
        expect(app.images["Oyun fotoğrafı"], "the photo is on the memory card")
        snap("anilar-fotograf")

        // A face for the winner, from the library too.
        tab("Oyuncular").tap()
        let mert = button(startingWith: "1. Mert: ")
        expect(mert)
        mert.tap()
        expect(app.images["Fotoğraf eklenmedi"])
        app.buttons["Düzenle"].tap()
        expect(text("Oyuncuyu düzenle"))
        app.buttons["Galeriden seç"].tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 15))
        photo.tap()
        expect(app.images["Seçilen oyuncu fotoğrafı"], "the chosen face is shown in the form", timeout: 20)
        expect(app.buttons["Fotoğrafı kaldır"])
        snap("oyuncu-formu-fotograf")
        app.buttons["Kaydet"].tap()
        expect(app.images["Oyuncunun fotoğrafı"])
        snap("oyuncu-sayfasi-fotograf")
        goBack()
        expect(app.navigationBars["Oyuncular"])
        snap("oyuncular-fotograf")

        // Still there after a restart.
        app.terminate()
        app.launch()
        tab("Oyuncular").tap()
        button(startingWith: "1. Mert: ").tap()
        expect(app.images["Oyuncunun fotoğrafı"])
        goBack()
        tab("Anılar").tap()
        text("Mert kazandı").tap()
        expect(app.images["Oyun fotoğrafı"])
        // Who sat at the table is listed only when there was more than one, which depends
        // on the players already on the phone.
        expect(app.buttons["Anıyı sil"])
        snap("ani-detayi-fotograf")
    }

    /// The dark appearance: the same screens on the dark table, following the system.
    func test4DarkAppearance() throws {
        app.terminate()
        XCUIDevice.shared.appearance = .dark
        addTeardownBlock { XCUIDevice.shared.appearance = .light }

        // Some simulators keep the old appearance until they are restarted. The system's
        // own Settings shows whether this one went dark; if it did not, there is nothing
        // to compare the app with.
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        Thread.sleep(forTimeInterval: 1.5)
        let systemIsDark = backgroundBrightness() < 0.3
        settings.terminate()
        try XCTSkipUnless(systemIsDark, "The simulator did not switch to dark. Set it dark, restart it and run again: xcrun simctl ui <device> appearance dark")

        launch()
        openIsland()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(backgroundBrightness(), 0.25, "the system is dark and the app is not: it should follow the system")
        choose("3D set")
        snap("koyu-tahta-3d")
        choose("Klasik")
        snap("koyu-tahta-klasik")
        let score = button(startingWith: "Denge puanı")
        score.tap()
        let detail = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Spiral dizilim'")).firstMatch
        expect(detail)
        snap("koyu-denge")
        closeSheet(showing: detail)
        app.buttons["Ada ayarları"].tap()
        expect(text("Ada ayarları"))
        snap("koyu-ada-ayarlari")
        closeSheet(showing: text("Ada ayarları"))
        // The setup may have been left half way by the test before.
        app.buttons.matching(NSPredicate(format: "label IN {'Adım adım kur', 'Devam et'}")).firstMatch.tap()
        expect(text("Adım adım kurulum"))
        snap("koyu-kurulum")
        app.buttons["Kurulumdan çık"].tap()

        tab("Anılar").tap()
        expect(text("Mert kazandı"))
        snap("koyu-anilar")
        text("Mert kazandı").tap()
        expect(app.buttons["Anıyı sil"])
        snap("koyu-ani-detayi")
        app.buttons["Düzenle"].tap()
        expect(text("Anıyı düzenle"))
        snap("koyu-ani-formu")
        app.buttons["Vazgeç"].tap()
        goBack()

        tab("Oyuncular").tap()
        expect(text("4 oyuncu"))
        snap("koyu-oyuncular")
        button(startingWith: "1. Mert: ").tap()
        expect(text("Sıralamanın lideri"))
        snap("koyu-oyuncu-sayfasi")
        app.buttons["Düzenle"].tap()
        expect(text("Oyuncuyu düzenle"))
        snap("koyu-oyuncu-formu")
        app.buttons["Vazgeç"].tap()
        goBack()
    }

    /// English, the app's first language: the same data, read in English.
    func test5English() {
        app.terminate()
        launch(language: "en")

        expect(app.navigationBars["Games"])
        openIsland("Tonight's island")
        expect(text("5–6 players · Balanced"))
        expect(app.buttons["Shuffle"])
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Island map. Row 1: '")).firstMatch.exists,
                      "the board describes itself in English")
        snap("en-board")
        app.buttons["Island settings"].tap()
        expect(text("Island settings"))
        expect(app.buttons["Classic"])
        expect(heading("Distribution"))
        expect(app.buttons["Build with these settings"])
        expect(app.switches["Shuffle the ports too"])
        snap("en-island-settings")
        app.buttons["Done"].tap()
        expectGone(text("Island settings"))
        app.buttons.matching(NSPredicate(format: "label IN {'Set up step by step', 'Continue'}")).firstMatch.tap()
        expect(text("Step-by-step setup"))
        // Wherever the setup was left, back to its first step.
        while app.buttons["Back"].exists { app.buttons["Back"].tap() }
        expect(heading("Step 1 / 32"))
        expect(text("31 steps left"))
        expect(text("Row 1 · spot 1 from the left"))
        expect(app.buttons["Next"])
        snap("en-setup")
        app.buttons["Leave the setup"].tap()

        tab("Memories").tap()
        expectMemories(1)
        expect(text("Mert won"))
        snap("en-memories")
        text("Mert won").tap()
        expect(app.buttons["Delete memory"])
        expect(heading("At the table"))
        snap("en-memory")
        app.buttons["Edit"].tap()
        expect(text("Edit memory"))
        expect(heading("Who played?"))
        expect(app.buttons["Winner: Mert"])
        snap("en-memory-form")
        app.buttons["Cancel"].tap()
        goBack()

        tab("Players").tap()
        expect(text("4 players"))
        expect(app.buttons["1. Mert: 1 game, 1 win"])
        // Everyone on the roster sat at that game; only Mert won it.
        expect(app.buttons["2. Işıl: 1 game, 0 wins"])
        snap("en-players")
        app.buttons["1. Mert: 1 game, 1 win"].tap()
        expect(text("Leads the standings"))
        expect(element("Games: 1"))
        expect(element("Win rate: 100%"))
        expect(heading("Their games"))
        snap("en-player")
        goBack()
    }

    /// When the App Store has a later version, the app offers it as it opens, in the
    /// phone's language; "Later" leaves the app as it was. An app left in the background
    /// offers it again when it comes back after a while, not each time it comes back.
    func test6UpdateOffer() {
        app.terminate()
        launch(storeVersion: "9.0")
        let offer = app.alerts["Yeni sürüm var"]
        expect(offer)
        expect(offer.staticTexts["9.0 sürümü App Store'da."])
        expect(offer.buttons["Güncelle"])
        snap("guncelleme-teklifi")
        offer.buttons["Sonra"].tap()
        expectGone(offer)
        expect(app.navigationBars["Oyunlar"])

        // Back from the home screen soon after: the store was just asked, nothing is offered.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        app.activate()
        expect(app.navigationBars["Oyunlar"])
        XCTAssertFalse(offer.waitForExistence(timeout: 3), "asked again too soon")

        // Back after the wait is over (here: three seconds): the offer is made again.
        app.terminate()
        launch(storeVersion: "9.0", updatePause: 3)
        expect(offer)
        offer.buttons["Sonra"].tap()
        expectGone(offer)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        app.activate()
        expect(offer)
        expect(offer.staticTexts["9.0 sürümü App Store'da."])
        offer.buttons["Sonra"].tap()
        expectGone(offer)

        app.terminate()
        launch(language: "en", storeVersion: "9.0")
        let english = app.alerts["A new version is available"]
        expect(english)
        expect(english.staticTexts["Version 9.0 is on the App Store."])
        expect(english.buttons["Update"])
        snap("en-update-offer")
        english.buttons["Later"].tap()
        expectGone(english)

        // The version this build already has, or an older one, is not offered.
        app.terminate()
        launch(storeVersion: "1.0")
        expect(app.navigationBars["Oyunlar"])
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "nothing to offer")
    }

    /// A memory says which game it is about: Catan, Flip 7, or any game named on the spot.
    func test7WhichGame() {
        func labelled(_ label: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        }
        // Asking whether a button beside the screen can be tapped is itself an error.
        func inSight(_ button: XCUIElement) -> Bool {
            let screen = app.windows.firstMatch.frame
            return button.frame.midX > screen.minX && button.frame.midX < screen.maxX
        }
        func slideGames() {
            let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick.'")).firstMatch.frame.midY
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 300, dy: row))
            start.press(forDuration: 0.02, thenDragTo: start.withOffset(CGVector(dx: -240, dy: 0)))
        }
        tab("Anılar").tap()
        app.buttons["Yeni anı ekle"].tap()
        expect(text("Yeni anı"))
        expect(app.buttons["pick.catan"])
        expect(app.buttons["pick.flip7"])

        // A night of Catan can carry its island; another game cannot.
        app.buttons["pick.catan"].tap()
        XCTAssertTrue(app.buttons["pick.catan"].isSelected)
        app.swipeUp()
        expect(text("O akşamın tahtasını ekle"))
        app.swipeDown()

        // A game the app has no tool for is named here, and needs its name.
        // It stands last in a row that is scrolled sideways.
        for _ in 0..<4 where !inSight(app.buttons["pick.new"]) { slideGames() }
        app.buttons["pick.new"].tap()
        let name = app.textFields["Oyunun adı"]
        expect(name)
        let newPlayer = app.textFields["Yeni oyuncunun adı"]
        if newPlayer.exists {
            newPlayer.tap()
            newPlayer.typeText("Kuzey\n")
        }
        let winner = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kazanan: '")).firstMatch
        if !winner.waitForExistence(timeout: 3) || !winner.isHittable { app.swipeUp(velocity: .slow) }
        expect(winner)
        winner.tap()
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        app.swipeUp()
        expect(text("Kaydetmek için oyunun adını yaz."))
        XCTAssertFalse(text("O akşamın tahtasını ekle").exists)
        app.swipeDown()
        name.tap()
        name.typeText("Tabu")
        snap("oyun-secimi")
        XCTAssertTrue(app.buttons["Kaydet"].isEnabled)
        app.buttons["Kaydet"].tap()

        // The newest card carries the game's stamp.
        expect(app.navigationBars["Anılar"])
        expect(labelled("Tabu"))
        snap("anilar-damga")

        // The game is now one of those offered, and the next memory starts with it.
        app.buttons["Yeni anı ekle"].tap()
        let again = app.buttons.matching(NSPredicate(format: "identifier == 'pick.other' AND label == 'Tabu'")).firstMatch
        expect(again)
        XCTAssertTrue(again.isSelected)
        XCTAssertTrue(inSight(again), "the game picked is in sight")
        app.buttons["Vazgeç"].tap()
        expectGone(text("Yeni anı"))

        // The standings can count one game alone.
        tab("Oyuncular").tap()
        expect(app.buttons["pick.all"])
        let only = app.buttons.matching(NSPredicate(format: "identifier == 'pick.other' AND label == 'Tabu'")).firstMatch
        expect(only)
        for _ in 0..<4 where !inSight(only) { slideGames() }
        only.tap()
        XCTAssertTrue(only.isSelected)
        snap("oyuncular-tek-oyun")
    }
}
