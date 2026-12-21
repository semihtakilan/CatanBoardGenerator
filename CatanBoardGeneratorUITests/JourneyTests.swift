import XCTest

/// Walks through the app the way a game night does: build an island, set it up,
/// record who won, look the memory up again.
///
/// The tests share the app's saved data and run in the order of their numbers, so
/// start from a fresh install: delete the app from the simulator first.
final class JourneyTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    // MARK: Helpers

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

    /// The system's back button, wherever this system puts it and whatever it calls it.
    private func goBack() {
        let byIdentifier = app.buttons["BackButton"]
        if byIdentifier.exists {
            byIdentifier.tap()
        } else {
            app.buttons.matching(NSPredicate(format: "label IN {'Anılar', 'Geri', 'Back'}")).firstMatch.tap()
        }
    }

    /// A tab, wherever this device puts its tabs (a bar at the bottom, or elsewhere).
    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    private func button(startingWith label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func expect(_ element: XCUIElement, _ message: String = "", timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message.isEmpty ? "missing: \(element)" : message, file: file, line: line)
    }

    private func expectGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        wait(for: [gone], timeout: 5)
    }

    /// Taps "Adayı kur". A tap that lands while the board screen is still sliding away
    /// can be swallowed, so it is tried once more if no board appears. A swallowed tap
    /// builds nothing, so this never builds two islands.
    private func buildIsland() {
        button(startingWith: "Adayı kur").tap()
        if !text("Bu akşamın adası").waitForExistence(timeout: 3) {
            button(startingWith: "Adayı kur").tap()
        }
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
        // Settings
        expect(app.navigationBars["Yeni ada kur"])
        XCTAssertFalse(text("Masadaki ada").exists, "no island yet, so nothing to reopen")
        snap("ayarlar")

        // Random mode locks the balance rule; balanced mode gives it back.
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
        expect(button(startingWith: "Adayı kur, 30 parça · 3D set · Dengeli"))
        buildIsland()
        expect(text("Bu akşamın adası"))
        expect(text("5–6 oyuncu · Dengeli"))
        snap("tahta-genisleme-3d")
        app.buttons["Adım adım kur"].tap()
        expect(text("ADIM 1 / 32"))
        app.buttons["Vazgeç"].tap()

        // Back to settings, base game. The island on the table can be reopened.
        app.buttons["Ayarlara dön"].tap()
        expect(text("Masadaki ada"))
        button(startingWith: "Masadaki ada").tap()
        expect(text("5–6 oyuncu · Dengeli"))
        app.buttons["Ayarlara dön"].tap()
        button(startingWith: "Temel oyun").tap()
        buildIsland()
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

        // Shuffle: a new island with the same settings. Earlier islands are not kept,
        // so there is nothing to go back to.
        let before = board().label
        app.buttons["Karıştır"].tap()
        wait(for: [expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: board())], timeout: 5)
        expect(text("Temel · Dengeli"))
        XCTAssertFalse(app.buttons["Önceki adaya dön"].exists, "no undo button")
        XCTAssertEqual(app.buttons.matching(identifier: "Karıştır").count, 1)

        // The island's settings open in a sheet on the board, so changing them needs no
        // trip back to the settings screen.
        let islandSettings = app.buttons["Ada ayarları"]
        islandSettings.tap()
        expect(text("Ada ayarları"))
        button(startingWith: "5–6 genişleme").tap()
        snap("ada-ayarlari")
        app.buttons["Bu ayarlarla yeni ada kur"].tap()
        expectGone(text("Ada ayarları"))
        expect(text("5–6 oyuncu · Dengeli"))
        // Closing the sheet without building keeps the island as it was.
        islandSettings.tap()
        expect(text("Ada ayarları"))
        button(startingWith: "Temel oyun").tap()
        closeSheet(showing: text("Ada ayarları"))
        expect(text("5–6 oyuncu · Dengeli"))
        // Back to the base game for the setup below.
        islandSettings.tap()
        button(startingWith: "Temel oyun").tap()
        app.buttons["Bu ayarlarla yeni ada kur"].tap()
        expect(text("Temel · Dengeli"))

        // The other look.
        app.buttons["Klasik"].tap()
        snap("tahta-temel-klasik")
        app.buttons["3D set"].tap()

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

        // Closing the app half way keeps the place.
        app.terminate()
        app.launch()
        expect(text("Masadaki ada"))
        expect(text("Kurulum yarıda kaldı"))
        snap("ayarlar-masadaki-ada")
        button(startingWith: "Masadaki ada").tap()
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
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)
        let name = app.textFields["Yeni oyuncunun adı"]
        expect(name, "an empty roster opens the name field by itself")
        name.tap()
        name.typeText("ışıl")
        app.buttons["Ekle"].tap()
        expect(button(startingWith: "I, Işıl"), "Turkish capital: ı becomes I, not İ")
        XCTAssertTrue(app.buttons["Kaydet"].isEnabled)
        expectGone(text("Kaydetmek için kazananı seç."))

        // A second player; typing an existing name again adds nobody.
        app.buttons["Oyuncu ekle"].tap()
        name.typeText("Deniz\n")
        expect(button(startingWith: "D, Deniz"))
        app.buttons["Oyuncu ekle"].tap()
        name.typeText("IŞIL\n")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'I, Işıl'")).count, 1)
        button(startingWith: "D, Deniz").tap()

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
        expect(text("1 oyun"))
        expect(text("1.si · Deniz"))
        snap("anilar-tek")

        // Detail, and that night's board (read-only).
        text("Son turda en uzun yol").tap()
        expect(text("O akşamın tahtası"))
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
        button(startingWith: "I, Işıl").tap()
        app.buttons["Kaydet"].tap()
        expect(text("1.si · Işıl"))
        goBack()
        expect(app.navigationBars["Anılar"])
        expect(text("1.si · Işıl"))

        // A second memory from the list, without a title or a board.
        app.buttons["Yeni anı ekle"].tap()
        button(startingWith: "D, Deniz").tap()
        // Tapped at its right end, where the switch itself is: on some systems a tap on
        // the row's text does not flip it.
        app.switches.matching(NSPredicate(format: "label BEGINSWITH 'O akşamın tahtasını ekle'")).firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        app.buttons["Kaydet"].tap()
        expect(text("2 oyun"))
        expect(text("DAHA ESKİ"))
        snap("anilar-iki")

        // Everything is still there after a restart.
        app.terminate()
        app.launch()
        tab("Anılar").tap()
        expect(text("2 oyun"))
        expect(text("DAHA ESKİ"))

        // Delete the newest; the other one takes its place.
        expect(text("Deniz kazandı"))
        text("Deniz kazandı").tap()
        XCTAssertFalse(text("O akşamın tahtası").exists)
        app.buttons["Anıyı sil"].tap()
        expect(text("Bu anı silinsin mi?"))
        snap("silme-onayi")
        app.buttons["Vazgeç"].tap()
        expect(app.buttons["Anıyı sil"])
        deleteOpenMemory()
        expect(app.navigationBars["Anılar"])
        expect(text("1 oyun"))
        expectGone(text("Deniz kazandı"))
        expect(text("Son turda en uzun yol"))

        // Delete the last one: the empty state returns, the players stay.
        text("Son turda en uzun yol").tap()
        deleteOpenMemory()
        expect(text("Henüz anı yok"))
        snap("anilar-bos")
        app.buttons["İlk anıyı ekle"].tap()
        expect(button(startingWith: "D, Deniz"), "the roster survives its memories")
        app.buttons["Vazgeç"].tap()
    }

    /// Both looks draw an island of each size.
    func test3BothLooks() {
        for pack in ["Temel oyun", "5–6 genişleme"] {
            expect(app.navigationBars["Yeni ada kur"])
            button(startingWith: pack).tap()
            buildIsland()
            expect(text("Bu akşamın adası"))
            app.buttons["3D set"].tap()
            snap("gorunum-3d")
            app.buttons["Klasik"].tap()
            snap("gorunum-klasik")
            board().pinch(withScale: 3, velocity: 2)
            expect(app.buttons["Haritayı sığdır"])
            snap("gorunum-klasik-yakin")
            app.buttons["3D set"].tap()
            expectGone(app.buttons["Haritayı sığdır"])
            snap("gorunum-3d-sigdi")
            app.buttons["Klasik"].tap()
            XCTAssertTrue(app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Ada haritası. 1. sıra: '")).firstMatch.exists
                || app.images.matching(NSPredicate(format: "label BEGINSWITH 'Ada haritası. 1. sıra: '")).firstMatch.exists,
                "the board describes itself to VoiceOver")

            // The setup's three kinds of step, in both looks.
            app.buttons["Adım adım kur"].tap()
            for _ in 0..<3 { app.buttons["Sonraki"].tap() }
            snap("kurulum-karo-klasik")
            app.buttons["3D set"].tap()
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
            app.buttons["Klasik"].tap()
            snap("kurulum-pullar-klasik")
            app.buttons["Sonraki"].tap()
            expect(text("Limanlar"))
            snap("kurulum-limanlar-klasik")
            app.buttons["3D set"].tap()
            snap("kurulum-limanlar-3d")
            app.buttons["Kurulumdan çık"].tap()
            app.buttons["Ayarlara dön"].tap()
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
        if !name.exists { app.buttons["Oyuncu ekle"].tap() }
        name.tap()
        name.typeText("Mert\n")
        expect(button(startingWith: "M, Mert"))

        app.buttons["Galeriden seç"].tap()
        // The first time, the picker shows a privacy note with its own icon above the
        // photos, so ask for a photo by its label rather than for "the first image".
        let photo = app.scrollViews.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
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

        // Still there after a restart.
        app.terminate()
        app.launch()
        tab("Anılar").tap()
        text("Mert kazandı").tap()
        expect(app.images["Oyun fotoğrafı"])
        snap("ani-detayi-fotograf")
    }

}
