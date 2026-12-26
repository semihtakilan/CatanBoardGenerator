import XCTest

/// A party: founding one, being invited to one, sharing memories, commenting, leaving.
///
/// The party of these tests lives in the app's memory and plays the friends' part
/// (`PARTY_TEST`), so they need no iCloud account and no network. Each test starts on an
/// empty phone (`FRESH_START`) and is walked in Turkish.
final class PartyTests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
    }

    /// `party`: "solo" to found one, "invite" to open a friend's link, nil for a phone
    /// that knows nothing of parties.
    private func launch(party: String?, fresh: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launchEnvironment["UPDATE_CHECK"] = "off"
        // The drawn world stands still, so the screen comes to rest.
        app.launchEnvironment["STILL_WORLD"] = "1"
        if let party { app.launchEnvironment["PARTY_TEST"] = party }
        if fresh { app.launchEnvironment["FRESH_START"] = "1" }
        app.launch()
    }

    // MARK: Helpers

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        shot += 1
        let image = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "parti-%02d-%@.png", shot, name))
            try? image.pngRepresentation.write(to: url)
        }
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label] }

    /// A section's small heading. It is shown in capitals, and a Turkish capital İ does
    /// not fold back to a plain i: the match ignores case and dots alike.
    private func heading(_ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[cd] %@", label)).firstMatch
    }

    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Anything on screen whose label has these words in it.
    private func element(containing label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func button(startingWith label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func button(containing label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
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

    /// The "..." beside each comment, in the order the comments are shown.
    private var commentOptions: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == 'Yorum seçenekleri'"))
    }

    /// Closes a menu that is open without choosing from it.
    private func closeMenu() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09)).tap()
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    private func goBack() {
        let byIdentifier = app.buttons["BackButton"]
        if byIdentifier.exists {
            byIdentifier.tap()
        } else {
            app.buttons.matching(NSPredicate(format: "label IN {'Anılar', 'Oyuncular', 'Geri'}")).firstMatch.tap()
        }
    }

    /// Adds a player from the players tab.
    private func addPlayer(_ name: String, first: Bool = false) {
        app.buttons[first ? "İlk oyuncuyu ekle" : "Yeni oyuncu ekle"].tap()
        expect(text("Yeni oyuncu"))
        let field = app.textFields["Oyuncunun adı"]
        expect(field)
        field.tap()
        field.typeText(name)
        app.buttons["Oyuncuyu kaydet"].tap()
        expectGone(text("Yeni oyuncu"))
    }

    /// Fills the new-memory form that is on screen and saves it.
    private func recordMemory(winner: String, title: String, share: Bool?) {
        expect(text("Yeni anı"))
        app.buttons["Kazanan: \(winner)"].tap()
        let field = app.textFields["Bu oyuna bir isim ver (isteğe bağlı)"]
        field.tap()
        field.typeText(title + "\n")
        let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Partiyle paylaş'")).firstMatch
        if let share {
            app.swipeUp()
            expect(toggle)
            XCTAssertEqual(toggle.value as? String, "1", "in a party a new memory is shared unless switched off")
            if !share {
                // The form may still be settling after the swipe: the tap is repeated
                // until the switch has taken it.
                let off = NSPredicate(format: "value == '0'")
                for _ in 0..<3 where toggle.value as? String != "0" {
                    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                    _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: off, object: toggle)], timeout: 2)
                }
                XCTAssertEqual(toggle.value as? String, "0")
            }
        } else {
            XCTAssertFalse(toggle.exists, "outside a party nothing asks about sharing")
        }
        app.buttons["Kaydet"].tap()
        expectGone(text("Yeni anı"))
    }

    // MARK: Founding a party

    func test1FoundParty() {
        launch(party: "solo", fresh: true)

        // The offer is on the players tab, even before there are players.
        tab("Oyuncular").tap()
        expect(text("Henüz oyuncu yok"))
        expect(button(startingWith: "Parti kur"))
        addPlayer("Işıl", first: true)
        addPlayer("Deniz")
        addPlayer("Kerem")
        expect(button(startingWith: "Parti kur"))
        snap("oyuncular-teklif")

        // Starting one: what it means, and who the founder is.
        button(startingWith: "Parti kur").tap()
        expect(heading("Sen hangisisin?"))
        expect(text("Bundan sonra kaydedilen anılar partiyle paylaşılır. Öncekiler yalnızca bu telefonda kalır."))
        let start = app.buttons["Partiyi kur"]
        XCTAssertFalse(start.isEnabled, "nobody picked yet")
        app.buttons["Ben Işıl"].tap()
        XCTAssertTrue(app.buttons["Ben Işıl"].isSelected)
        XCTAssertTrue(start.isEnabled)
        snap("parti-kur")
        start.tap()
        expectGone(heading("Sen hangisisin?"))

        // The party's card: its members, how to invite. The friend (played by the test
        // party) takes the first free player.
        expect(text("Parti"))
        expect(text("2 üye · Güncel"), "the founder and the friend who joined")
        expect(app.buttons["Arkadaşlarını davet et"])
        expect(element("Işıl: 0 oyun, 0 galibiyet, Sen"))
        expect(element("Deniz: 0 oyun, 0 galibiyet, Partide"))
        expect(element("Kerem: 0 oyun, 0 galibiyet"))
        snap("parti-karti")

        // A friend's profile is theirs: no editing, no deleting.
        element("Deniz: 0 oyun, 0 galibiyet, Partide").tap()
        expect(text("Partide"))
        XCTAssertFalse(app.buttons["Düzenle"].exists)
        XCTAssertFalse(app.buttons["Oyuncuyu sil"].exists)
        goBack()
        // One's own can be edited, not deleted.
        element("Işıl: 0 oyun, 0 galibiyet, Sen").tap()
        expect(text("Partideki profilin"))
        expect(app.buttons["Düzenle"])
        XCTAssertFalse(app.buttons["Oyuncuyu sil"].exists)
        goBack()
        // A guest is anyone's to change.
        element("Kerem: 0 oyun, 0 galibiyet").tap()
        expect(app.buttons["Düzenle"])
        expect(app.buttons["Oyuncuyu sil"])
        goBack()

        // A memory recorded in the party is shared; the friend comments on it.
        tab("Anılar").tap()
        app.buttons["İlk anıyı ekle"].tap()
        recordMemory(winner: "Deniz", title: "Liman savaşı", share: true)
        expect(text("Liman savaşı"))
        expect(text("Işıl ekledi"), "the card names who added it")
        expect(element(containing: "partiyle paylaşıldı, 1 yorum"), "the card counts the friend's comment")
        text("Liman savaşı").tap()
        expect(text("Partiyle paylaşıldı · sen ekledin"))
        expect(heading("Yorumlar"))
        expect(text("Rematch on Friday!"), "the friend's comment arrives")
        expect(text("Deniz"), "under the name they go by in the party")
        // A friend's comment is not this phone's to delete; it can be reported.
        expect(commentOptions.firstMatch)
        XCTAssertEqual(commentOptions.count, 1)
        // On a small phone the comments begin behind the field to write one in.
        app.swipeUp()
        commentOptions.firstMatch.tap()
        expect(app.buttons["Yorumu bildir"])
        expect(app.buttons["Bu üyeyi gizle"])
        XCTAssertFalse(app.buttons["Yorumu sil"].exists, "a friend's comment is not this phone's to delete")
        snap("menu")
        closeMenu()
        XCTAssertFalse(app.buttons["Anı seçenekleri"].exists, "one's own memory is edited, not reported")
        snap("ani-yorumlar")

        // Writing one, and taking it back.
        let field = app.textFields["Yorum yaz"]
        expect(field)
        XCTAssertFalse(app.buttons["Yorumu gönder"].isEnabled)
        field.tap()
        field.typeText("Bu sefer şans bendeydi")
        app.buttons["Yorumu gönder"].tap()
        expect(text("Bu sefer şans bendeydi"))
        snap("ani-yorum-yazildi")
        XCTAssertEqual(commentOptions.count, 2)
        commentOptions.element(boundBy: 1).tap()
        expect(app.buttons["Yorumu sil"])
        XCTAssertFalse(app.buttons["Yorumu bildir"].exists, "one's own comment is deleted, not reported")
        app.buttons["Yorumu sil"].tap()
        expectGone(text("Bu sefer şans bendeydi"))
        expect(text("Rematch on Friday!"))

        // Hiding the friend: their comment goes from this phone, the memory stays (it
        // is this phone's own), and the card no longer counts the comment.
        commentOptions.firstMatch.tap()
        app.buttons["Bu üyeyi gizle"].tap()
        expect(text("Deniz gizlensin mi?"))
        snap("uye-gizle")
        app.alerts.buttons["Gizle"].tap()
        expectGone(text("Rematch on Friday!"))
        expect(text("Henüz yorum yok. İlkini sen yaz."))
        XCTAssertFalse(commentOptions.firstMatch.exists)
        goBack()
        expect(element(containing: "partiyle paylaşıldı"))
        XCTAssertFalse(element(containing: "1 yorum").exists, "a hidden member's comment is not counted")
        // The party's options bring them back.
        tab("Oyuncular").tap()
        app.buttons["Parti seçenekleri"].tap()
        expect(app.buttons["Gizlenen üyeleri göster"])
        app.buttons["Gizlenen üyeleri göster"].tap()
        app.buttons["Parti seçenekleri"].tap()
        expect(app.buttons["Partiyi kapat"])
        XCTAssertFalse(app.buttons["Gizlenen üyeleri göster"].exists, "nobody is hidden any more")
        closeMenu()
        tab("Anılar").tap()
        expect(element(containing: "partiyle paylaşıldı, 1 yorum"))

        // A game with other people stays on this phone.
        app.buttons["Yeni anı ekle"].tap()
        recordMemory(winner: "Kerem", title: "Aile turnuvası", share: false)
        expect(text("Aile turnuvası"))
        expect(element(containing: "yalnızca bu telefonda"))
        expect(button(containing: "kazanan Deniz, partiyle paylaşıldı, 1 yorum"), "the shared one says so, with its comments")
        snap("anilar-ortak-ve-ozel")
        text("Aile turnuvası").tap()
        expect(text("Yalnızca bu telefonda"))
        XCTAssertFalse(heading("Yorumlar").exists)
        XCTAssertFalse(app.textFields["Yorum yaz"].exists)
        goBack()

        // The party is still there after the app was closed.
        app.terminate()
        launch(party: "solo")
        tab("Oyuncular").tap()
        expect(text("Parti"))
        expect(element("1. Deniz: 2 oyun, 1 galibiyet, Partide"))

        // Closing it: everything stays on the phone as its own.
        app.buttons["Parti seçenekleri"].tap()
        app.buttons["Partiyi kapat"].tap()
        expect(text("Parti herkes için kapatılsın mı?"))
        app.alerts.buttons["Partiyi kapat"].tap()
        expect(button(startingWith: "Parti kur"))
        expect(element("1. Deniz: 2 oyun, 1 galibiyet"))
        tab("Anılar").tap()
        button(containing: "kazanan Deniz").tap()
        expect(heading("Yorumlar"), "the comments stay, to be read")
        expect(text("Rematch on Friday!"))
        XCTAssertFalse(commentOptions.firstMatch.exists, "nothing to report or hide after the party")
        XCTAssertFalse(app.textFields["Yorum yaz"].exists, "nothing to write to after the party")
        expect(app.buttons["Düzenle"])
        expect(app.buttons["Anıyı sil"])
    }

    // MARK: Being invited

    func test2JoinParty() {
        // A phone with a player and a memory of its own, from before any party.
        launch(party: nil, fresh: true)
        tab("Oyuncular").tap()
        addPlayer("south", first: true)
        tab("Anılar").tap()
        app.buttons["İlk anıyı ekle"].tap()
        recordMemory(winner: "South", title: "Eski oyun", share: nil)
        app.terminate()

        // A friend's link is opened. The party has North (the friend), South and East.
        launch(party: "invite")
        expect(text("Partidesin"), timeout: 10)
        expect(heading("Sen hangisisin?"))
        expect(app.buttons["Ben South"], "this phone's South and the party's are one player")
        expect(app.buttons["Ben East"])
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Ben South'")).count, 1)
        XCTAssertFalse(app.buttons["Ben North"].exists, "North is the friend's profile")
        let claim = app.buttons["Bu benim"]
        XCTAssertFalse(claim.isEnabled)

        // A name that is already somebody's profile is refused.
        let name = app.textFields["Adın"]
        name.tap()
        name.typeText("north")
        expect(text("Partide bu adı kullanan biri zaten var."))
        XCTAssertFalse(claim.isEnabled)
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        snap("sen-hangisisin")
        app.buttons["Ben East"].tap()
        XCTAssertTrue(claim.isEnabled)
        claim.tap()
        expectGone(heading("Sen hangisisin?"))

        // The roster is the party's now, with this phone's member marked.
        tab("Oyuncular").tap()
        expect(text("2 üye · Güncel"))
        expect(button(containing: "East: 1 oyun, 0 galibiyet, Sen"))
        expect(button(containing: "North: 1 oyun, 0 galibiyet, Partide"))
        expect(button(containing: "South: 2 oyun, 2 galibiyet"), "the phone's own game and the party's both count")
        snap("katildi-oyuncular")

        // The party's memory is here with its comment; the old one stays private.
        tab("Anılar").tap()
        expect(text("Eski oyun"))
        expect(element(containing: "yalnızca bu telefonda"))
        let harbour = button(containing: "partiyle paylaşıldı, 1 yorum")
        expect(harbour)
        snap("katildi-anilar")
        harbour.tap()
        expect(text("Harbour race"))
        expect(text("Partiyle paylaşıldı · North ekledi"))
        expect(text("Rematch on Friday!"))
        XCTAssertFalse(app.buttons["Düzenle"].exists, "a friend's memory is theirs to change")
        XCTAssertFalse(app.buttons["Anıyı sil"].exists)

        // Commenting as East.
        let field = app.textFields["Yorum yaz"]
        field.tap()
        field.typeText("Ben de varım")
        app.buttons["Yorumu gönder"].tap()
        expect(text("Ben de varım"))
        expect(text("East"))
        snap("katildi-yorum")

        // One's own comment is deleted, not reported; a friend's is reported, not deleted.
        XCTAssertEqual(commentOptions.count, 2)
        commentOptions.element(boundBy: 1).tap()
        expect(app.buttons["Yorumu sil"])
        XCTAssertFalse(app.buttons["Yorumu bildir"].exists)
        XCTAssertFalse(app.buttons["Bu üyeyi gizle"].exists)
        closeMenu()
        commentOptions.firstMatch.tap()
        expect(app.buttons["Bu üyeyi gizle"])
        XCTAssertFalse(app.buttons["Yorumu sil"].exists)
        app.buttons["Yorumu bildir"].tap()
        expect(text("Bu yorum bildirilsin mi?"))
        expect(app.alerts.buttons["Bildir ve üyeyi gizle"])
        snap("yorumu-bildir")
        app.alerts.buttons["Bildir"].tap()
        // The stand-in party opens no mail app: the report is copied and the address shown.
        expect(text("Bildirim açılamadı"))
        expect(element(containing: "semihtakilan.dev@gmail.com"))
        app.alerts.buttons["Tamam"].tap()
        expect(text("Rematch on Friday!"), "reported, not hidden")

        // The memory is a friend's too: it can be reported, and the friend hidden.
        app.buttons["Anı seçenekleri"].tap()
        expect(app.buttons["Bu üyeyi gizle"])
        app.buttons["Anıyı bildir"].tap()
        expect(text("Bu anı bildirilsin mi?"))
        app.alerts.buttons["Bildir ve üyeyi gizle"].tap()
        expect(text("Bildirim açılamadı"))
        app.alerts.buttons["Tamam"].tap()
        // It leaves the screen and the list, and counts nowhere.
        expect(text("Eski oyun"))
        expectGone(text("Harbour race"))
        XCTAssertFalse(button(containing: "partiyle paylaşıldı").exists, "a hidden member's memory is not listed")
        expectMemories(1)
        snap("gizlendi-anilar")
        tab("Oyuncular").tap()
        expect(button(containing: "South: 1 oyun, 1 galibiyet"), "nor does it count in the figures")
        expect(button(containing: "North: 0 oyun, 0 galibiyet, Partide"))
        expect(button(containing: "East: 0 oyun, 0 galibiyet, Sen"))
        button(containing: "South: 1 oyun, 1 galibiyet").tap()
        expect(element(containing: "Eski oyun"))
        XCTAssertFalse(element(containing: "Harbour race").exists, "a player's page lists only what is shown")
        goBack()

        // Bringing them back: the memory, its comments and the figures return.
        app.buttons["Parti seçenekleri"].tap()
        app.buttons["Gizlenen üyeleri göster"].tap()
        expect(button(containing: "South: 2 oyun, 2 galibiyet"))
        tab("Anılar").tap()
        expect(button(containing: "partiyle paylaşıldı, 2 yorum"))
        expectMemories(2)

        // Leaving: the party's memory stays as this phone's own.
        tab("Oyuncular").tap()
        app.buttons["Parti seçenekleri"].tap()
        XCTAssertFalse(app.buttons["Gizlenen üyeleri göster"].exists)
        app.buttons["Partiden ayrıl"].tap()
        expect(text("Partiden ayrılıyor musun?"))
        app.alerts.buttons["Partiden ayrıl"].tap()
        expect(button(startingWith: "Parti kur"))
        tab("Anılar").tap()
        let kept = button(containing: "kazanan South")
        expect(kept)
        XCTAssertFalse(button(containing: "partiyle paylaşıldı").exists)
    }

    // MARK: Without the stand-in

    /// The real thing, as far as a simulator goes: asking iCloud whether a party can be
    /// started must not trip anything up, and a phone that is not signed in is told so.
    func test3AsksICloud() {
        launch(party: nil, fresh: true)
        tab("Oyuncular").tap()
        button(startingWith: "Parti kur").tap()
        expect(heading("Sen hangisisin?"))
        let name = app.textFields["Adın"]
        name.tap()
        name.typeText("Deniz")
        let signIn = text("Parti kurmak için Ayarlar'dan iCloud'a giriş yap.")
        if signIn.waitForExistence(timeout: 8) {
            XCTAssertFalse(app.buttons["Partiyi kur"].isEnabled, "no account, no party")
            snap("icloud-yok")
        }
        expect(heading("Sen hangisisin?"), "the sheet is still up: asking iCloud did no harm")
        app.buttons["Vazgeç"].tap()
        expect(button(startingWith: "Parti kur"))
    }
}
