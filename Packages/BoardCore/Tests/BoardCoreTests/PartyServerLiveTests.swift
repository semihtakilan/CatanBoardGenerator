import CoreGraphics
import CryptoKit
import ImageIO
import XCTest
@testable import BoardCore

/// Counts what a phone asks of the real server, so a check can say "and nothing was fetched".
actor Tally {
    private(set) var asked: [String: Int] = [:]
    func note(_ what: String) { asked[what, default: 0] += 1 }
    func count(_ what: String) -> Int { asked[what, default: 0] }
}

struct Counted: PartyBackend {
    let server: PartyServer
    let tally: Tally

    func changes(in party: String, since: Int) async throws -> PartyServer.Changes? {
        await tally.note("changes")
        return try await server.changes(in: party, since: since)
    }
    func row<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row? {
        try await server.row(type, id: id, in: party)
    }
    func store<Row: PartyRow>(_ row: Row, over seq: Int?, reviving: Bool) async throws -> PartyServer.Stored<Row> {
        await tally.note("store")
        return try await server.store(row, over: seq, reviving: reviving)
    }
    func remove<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row? {
        try await server.remove(type, id: id, in: party)
    }
    func addPhoto(_ data: Data, name: String, contentType: String, to party: String) async throws {
        await tally.note("addPhoto")
        try await server.addPhoto(data, name: name, contentType: contentType, to: party)
    }
    func photo(_ name: String, in party: String) async throws -> Data {
        await tally.note("photo")
        return try await server.photo(name, in: party)
    }
    func removePhotos(_ names: [String], in party: String) async throws {
        try await server.removePhotos(names, in: party)
    }
    func photosInUse(_ names: [String], in party: String) async throws -> Set<String> {
        try await server.photosInUse(names, in: party)
    }
}

/// The client against a real project, with two signed-in accounts. Skipped unless it is
/// told where:
///
///     SUPABASE_URL=https://<ref>.supabase.co SUPABASE_KEY=<publishable key> \
///     CHECK_PASSWORD=<the password given in live_accounts.sql> \
///     swift test --package-path Packages/BoardCore --filter PartyServerLiveTests
///
/// Needs the two accounts of `Server/supabase/tests/live_accounts.sql`. Both delete
/// themselves at the end, photos and all. Never against the project people use.
final class PartyServerLiveTests: XCTestCase {
    private let a = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", b = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"

    private func name(_ data: Data, _ ending: String) -> String {
        SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined() + "." + ending
    }

    private func bytes(_ count: Int) -> Data {
        Data((0..<count).map { _ in UInt8.random(in: 0...255) })
    }

    /// A picture a camera could have taken: large, and with a place written into it.
    private func snapshot(width: Int, height: Int, shade: Int) -> Data {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                bytes[i] = UInt8(x * 255 / width)
                bytes[i + 1] = UInt8(y * 255 / height)
                bytes[i + 2] = UInt8(shade)
            }
        }
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let data = NSMutableData()
        let writer = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
        let place: [CFString: Any] = [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLatitudeRef: "N",
                                      kCGImagePropertyGPSLongitude: 29.0, kCGImagePropertyGPSLongitudeRef: "E"]
        CGImageDestinationAddImage(writer, context.makeImage()!, [kCGImagePropertyGPSDictionary: place] as CFDictionary)
        CGImageDestinationFinalize(writer)
        return data as Data
    }

    private func properties(of data: Data) -> [CFString: Any] {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] } ?? [:]
    }

    /// Two phones kept in step through the real server, with real photos.
    @MainActor
    private func twoPhones(_ adaServer: PartyServer, _ boraServer: PartyServer) async throws {
        let made = try await adaServer.createParty(title: "Saturday")
        _ = try await boraServer.joinParty(invite: made.invite)
        let adaTally = Tally(), boraTally = Tally()
        let ada = FakePhone(a, backend: Counted(server: adaServer, tally: adaTally), photos: .pressed, state: .init(party: made.id))
        let bora = FakePhone(b, backend: Counted(server: boraServer, tally: boraTally), photos: .pressed, state: .init(party: made.id))
        let day = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 3600).rounded())
        let table = snapshot(width: 2400, height: 1800, shade: 40), face = snapshot(width: 800, height: 800, shade: 200)

        // The founder's roster and a memory with a photo.
        ada.change(.player(.init(id: "player-ada", name: "Ada", createdAt: day, ownerID: a, modifiedAt: day)))
        ada.change(.player(.init(id: "player-guest", name: "Guest", photo: face, createdAt: day, modifiedAt: day)))
        ada.change(.memory(.init(id: "memory-one", date: day, winner: "Ada", players: ["Ada", "Guest"], title: "A long night", photo: table,
                                 board: Data("{\"seed\":4,\"tiles\":[\"wood\",\"ore\"]}".utf8), createdAt: day, authorID: a, authorName: "Ada",
                                 modifiedAt: day, game: "flip7", scores: Data("{\"rounds\":[[10,7.5]]}".utf8),
                                 playerIDs: ["player-ada", "player-guest"], winnerID: "player-ada")))
        await ada.sync.refresh()
        XCTAssertEqual(ada.sync.pending, 0)
        XCTAssertEqual(ada.letGo, [])
        let folder = try await adaServer.photos(in: made.id)
        XCTAssertEqual(folder.count, 3, "The whole picture, the small one and a face")
        XCTAssertEqual(ada.memory("memory-one")?.photo, table, "The phone that took the photo keeps it as it was")

        // The other phone takes it all in.
        await bora.sync.refresh()
        let taken = try XCTUnwrap(bora.memory("memory-one"))
        XCTAssertEqual(taken.title, "A long night")
        XCTAssertEqual(taken.playerIDs, ["player-ada", "player-guest"])
        XCTAssertEqual(taken.board.flatMap(JSONValue.init(data:)), JSONValue(data: Data("{\"seed\":4,\"tiles\":[\"wood\",\"ore\"]}".utf8)))
        XCTAssertEqual(taken.scores.flatMap(JSONValue.init(data:)), JSONValue(data: Data("{\"rounds\":[[10,7.5]]}".utf8)))
        XCTAssertEqual(taken.date, day)
        let photo = try XCTUnwrap(taken.photo), meta = try XCTUnwrap(PartyMeta(taken.meta))
        XCTAssertTrue(PhotoCodec.matches(photo, name: try XCTUnwrap(meta.photo)), "The file is what its name says")
        let seen = properties(of: photo)
        XCTAssertEqual(seen[kCGImagePropertyPixelWidth] as? Int, 1600)
        XCTAssertEqual(seen[kCGImagePropertyPixelHeight] as? Int, 1200)
        XCTAssertNil(seen[kCGImagePropertyGPSDictionary], "Where it was taken never left the first phone")
        XCTAssertNotNil(properties(of: table)[kCGImagePropertyGPSDictionary])
        XCTAssertLessThan(photo.count, table.count)
        let guestFace = try XCTUnwrap(bora.player("player-guest")?.photo)
        XCTAssertEqual(properties(of: guestFace)[kCGImagePropertyPixelWidth] as? Int, 256)
        var fetched = await boraTally.count("photo")
        XCTAssertEqual(fetched, 2)

        // The newcomer says which player they are, and comments.
        var mine = try XCTUnwrap(bora.player("player-guest"))
        mine.ownerID = b
        mine.name = "Bora"
        mine.modifiedAt = day.addingTimeInterval(60)
        bora.change(.player(mine))
        bora.change(.comment(.init(id: "comment-one", memoryID: "memory-one", authorID: b, authorName: "Bora", text: "Well played", createdAt: day.addingTimeInterval(90))))
        await bora.sync.refresh()
        XCTAssertEqual(bora.sync.pending, 0)
        XCTAssertEqual(bora.letGo, [])
        let sentByBora = await boraTally.count("addPhoto")
        XCTAssertEqual(sentByBora, 0, "The face the party already has is not sent again")
        await ada.sync.refresh()
        XCTAssertEqual(ada.player("player-guest")?.name, "Bora")
        XCTAssertEqual(ada.player("player-guest")?.ownerID, b)
        XCTAssertNotNil(ada.items[PartyKey(.comment, "comment-one")])
        let fetchedByAda = await adaTally.count("photo")
        XCTAssertEqual(fetchedByAda, 0, "The face it sent itself is not fetched")

        // Words change, the photo does not travel again.
        var edited = try XCTUnwrap(ada.memory("memory-one"))
        edited.title = "A longer night"
        edited.modifiedAt = day.addingTimeInterval(120)
        ada.change(.memory(edited))
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertEqual(bora.memory("memory-one")?.title, "A longer night")
        XCTAssertEqual(bora.memory("memory-one")?.photo, photo)
        let sentByAda = await adaTally.count("addPhoto")
        XCTAssertEqual(sentByAda, 3)
        fetched = await boraTally.count("photo")
        XCTAssertEqual(fetched, 2)

        // Nobody rewrites another member's memory, whatever their phone tries.
        var hacked = try XCTUnwrap(bora.memory("memory-one"))
        hacked.title = "Hacked"
        hacked.modifiedAt = day.addingTimeInterval(600)
        bora.change(.memory(hacked))
        await bora.sync.refresh()
        XCTAssertEqual(bora.memory("memory-one")?.title, "A longer night")
        XCTAssertEqual(bora.sync.pending, 0)

        // Both change the founder's player before either hears of the other: the later change stays.
        var early = try XCTUnwrap(ada.player("player-ada")), late = early
        early.name = "Ada L."
        early.modifiedAt = day.addingTimeInterval(200)
        late.name = "Ada Lovelace"
        late.modifiedAt = day.addingTimeInterval(300)
        let second = FakePhone(a, backend: Counted(server: adaServer, tally: adaTally), photos: .pressed, state: try XCTUnwrap(ada.kept))
        second.items = ada.items
        ada.change(.player(early))
        await ada.sync.refresh()
        second.change(.player(late))
        await second.sync.refresh()
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertEqual(second.player("player-ada")?.name, "Ada Lovelace")
        XCTAssertEqual(ada.player("player-ada")?.name, "Ada Lovelace")
        XCTAssertEqual(bora.player("player-ada")?.name, "Ada Lovelace")

        // Taken back and shared again.
        let own = try XCTUnwrap(ada.memory("memory-one"))
        ada.sync.send(saves: [], deletes: [PartyKey(.memory, "memory-one")])
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertNil(bora.memory("memory-one"))
        XCTAssertNil(bora.items[PartyKey(.comment, "comment-one")], "Its comments went with it")
        var left = try await adaServer.photos(in: made.id)
        XCTAssertEqual(left.count, 1, "Only the face is left in the folder")
        var again = own
        again.meta = nil
        again.modifiedAt = day.addingTimeInterval(400)
        ada.items[PartyKey(.memory, "memory-one")] = .memory(again)
        ada.sync.send(saves: [PartyKey(.memory, "memory-one")], deletes: [])
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertEqual(bora.memory("memory-one")?.title, "A longer night")
        XCTAssertNotNil(bora.memory("memory-one")?.photo)
        XCTAssertNotNil(ada.memory("memory-one"))
        left = try await adaServer.photos(in: made.id)
        XCTAssertEqual(left.count, 3)

        // The founder closes the party: the other phone is told it has ended, and the folder is empty.
        try await adaServer.closeParty(made.id)
        await bora.sync.refresh()
        XCTAssertTrue(bora.ended)
        XCTAssertNotNil(bora.memory("memory-one"), "What the party shared stays on the phone")
    }

    func testTwoAccountsShareAParty() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let address = environment["SUPABASE_URL"].flatMap(URL.init(string:)), let key = environment["SUPABASE_KEY"],
              let password = environment["CHECK_PASSWORD"] else {
            throw XCTSkip("No project to check against")
        }
        let place = PartyServer.Place(url: address, key: key)
        let clock = Clock(real: true), vault = MemoryVault()
        let ada = PartyServer(place: place, vault: vault, now: { clock.now })
        let bora = PartyServer(place: place, vault: MemoryVault())

        let session = try await ada.signIn(email: "check-a@example.com", password: password)
        XCTAssertEqual(session.userID, a)
        try await bora.signIn(email: "check-b@example.com", password: password)

        var party: String?
        do {
            // Profiles: made once, changed after.
            let none = try await ada.profile()
            XCTAssertNil(none)
            try await ada.saveProfile(name: "Ada", photo: nil)
            let changed = try await ada.saveProfile(name: "Ada L.", photo: "face.heic")
            XCTAssertEqual(changed, .init(id: a, name: "Ada L.", photo: "face.heic"))
            let read = try await ada.profile()
            XCTAssertEqual(read, changed)
            try await bora.saveProfile(name: "Bora", photo: nil)

            // A party, and a stranger outside it.
            let made = try await ada.createParty(title: "  Friday night  ")
            party = made.id
            XCTAssertEqual(made.title, "Friday night")
            XCTAssertEqual(made.founder, a)
            let mine = try await ada.parties()
            XCTAssertEqual(mine.map(\.id), [made.id])
            let theirs = try await bora.parties()
            XCTAssertEqual(theirs, [])
            let hidden = try await bora.changes(in: made.id, since: 0)
            XCTAssertNil(hidden, "A stranger is told nothing")

            // Rows. The time is one a phone would give: with more than a thousandth to it.
            let when = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 * 1_000_000).rounded() / 1_000_000)
            let adaPlayer = PartyServer.Player(partyID: made.id, id: "player-ada", profileID: a, name: "Ada", createdAt: when, modifiedAt: when)
            let guest = PartyServer.Player(partyID: made.id, id: "player-guest", name: "Guest", createdAt: when, modifiedAt: when)
            guard case .stored(let storedAda) = try await ada.store(adaPlayer, over: nil),
                  case .stored(let storedGuest) = try await ada.store(guest, over: nil) else { return XCTFail("The players were not stored") }
            XCTAssertEqual([storedAda.seq, storedGuest.seq], [1, 2])
            XCTAssertEqual(storedAda.createdAt.timeIntervalSince1970, when.timeIntervalSince1970, accuracy: 0.000_001, "A time comes back as it went")
            let again = try await ada.store(guest, over: nil)
            XCTAssertEqual(again, .stale(storedGuest), "A row sent twice is there once")
            let sneaked = try await bora.store(PartyServer.Player(partyID: made.id, id: "player-sneak", name: "Sneak", createdAt: when, modifiedAt: when), over: nil)
            XCTAssertEqual(sneaked, .refused(nil), "A stranger adds no player")

            let full = bytes(60_000), thumb = bytes(9_000)
            let scores = JSONValue.object(["players": .array([.string("Ada"), .string("Guest")]), "rounds": .array([.array([.number(10), .number(7.5)])])])
            let memory = PartyServer.Memory(partyID: made.id, id: "memory-ada", authorID: a, authorName: "Ada", date: when, winner: "Ada",
                                            winnerID: "player-ada", players: ["Ada", "Guest"], playerIDs: ["player-ada", "player-guest"],
                                            title: "A long night", note: "", photo: name(full, "heic"), thumb: name(thumb, "heic"),
                                            game: "flip7", scores: scores, createdAt: when, modifiedAt: when)
            guard case .stored(let storedMemory) = try await ada.store(memory, over: nil) else { return XCTFail("The memory was not stored") }
            XCTAssertEqual(storedMemory.seq, 3)
            XCTAssertEqual(storedMemory.scores, scores, "A scoreboard comes back as it went")
            XCTAssertEqual(storedMemory.playerIDs, ["player-ada", "player-guest"])

            // Photos.
            try await ada.addPhoto(full, name: name(full, "heic"), contentType: "image/heic", to: made.id)
            try await ada.addPhoto(thumb, name: name(thumb, "heic"), contentType: "image/heic", to: made.id)
            try await ada.addPhoto(full, name: name(full, "heic"), contentType: "image/heic", to: made.id)
            let listed = try await ada.photos(in: made.id)
            XCTAssertEqual(listed.sorted(), [name(full, "heic"), name(thumb, "heic")].sorted(), "The same photo is kept once")
            do {
                try await ada.addPhoto(bytes(1_200_000), name: "big.jpg", contentType: "image/jpeg", to: made.id)
                XCTFail("A file over the limit should be refused")
            } catch let error as ServerError {
                guard case .refused(let status, _, _) = error else { return XCTFail("\(error)") }
                XCTAssertEqual(status, 413)
                XCTAssertFalse(error.isPassing)
            }
            do {
                _ = try await bora.photo(name(full, "heic"), in: made.id)
                XCTFail("A stranger should read no photo")
            } catch let error as ServerError {
                guard case .refused = error else { return XCTFail("\(error)") }
            }
            do {
                try await bora.addPhoto(thumb, name: "sneak.jpg", contentType: "image/jpeg", to: made.id)
                XCTFail("A stranger should add no photo")
            } catch let error as ServerError {
                guard case .refused = error else { return XCTFail("\(error)") }
            }

            // Joining.
            do {
                _ = try await bora.joinParty(invite: "not-the-link")
                XCTFail("A wrong link should let nobody in")
            } catch let error as ServerError {
                guard case .refused = error else { return XCTFail("\(error)") }
            }
            let joined = try await bora.joinParty(invite: made.invite)
            XCTAssertEqual(joined.id, made.id)
            let twice = try await bora.joinParty(invite: made.invite)
            XCTAssertEqual(twice.id, made.id)
            let members = try await bora.members(of: made.id)
            XCTAssertEqual(members, [a, b])
            let seen = try await bora.photo(name(full, "heic"), in: made.id)
            XCTAssertEqual(seen, full, "A member reads a photo, byte for byte")

            // Whose row is whose.
            var hacked = storedMemory
            hacked.title = "Hacked"
            let refused = try await bora.store(hacked, over: storedMemory.seq)
            XCTAssertEqual(refused, .refused(storedMemory), "Nobody changes another member's memory")

            var claimed = storedGuest
            claimed.profileID = b
            claimed.name = "Bora"
            guard case .stored(let storedBora) = try await bora.store(claimed, over: storedGuest.seq) else { return XCTFail("The guest was not taken") }
            XCTAssertEqual(storedBora.seq, 4)
            var late = storedGuest
            late.name = "Late"
            let stale = try await ada.store(late, over: storedGuest.seq)
            XCTAssertEqual(stale, .stale(storedBora), "A change made on an older version brings the newer one back")

            let comment = PartyServer.Comment(partyID: made.id, id: "comment-bora", memoryID: "memory-ada", authorID: b, authorName: "Bora", text: "Well played", createdAt: when)
            guard case .stored(let storedComment) = try await bora.store(comment, over: nil) else { return XCTFail("The comment was not stored") }
            XCTAssertEqual(storedComment.seq, 5)

            // The run of changes.
            let all = try await bora.changes(in: made.id, since: 0)
            XCTAssertEqual(all?.seq, 5)
            XCTAssertEqual(all?.upto, 5)
            XCTAssertEqual(all?.players, [storedAda, storedBora])
            XCTAssertEqual(all?.memories, [storedMemory])
            XCTAssertEqual(all?.comments, [storedComment])
            let late3 = try await ada.changes(in: made.id, since: 3)
            XCTAssertEqual(late3?.players.map(\.id), ["player-guest"])
            XCTAssertEqual(late3?.memories, [])

            // A token that has run out is renewed with the real service.
            let before = await ada.session?.accessToken
            clock.pass(3600)
            let still = try await ada.parties()
            XCTAssertEqual(still.map(\.id), [made.id])
            let after = await ada.session?.accessToken
            XCTAssertNotEqual(before, after)
            XCTAssertEqual(vault.load()?.accessToken, after)

            // Removing.
            let notMine = try await bora.remove(PartyServer.Memory.self, id: "memory-ada", in: made.id)
            XCTAssertNil(notMine, "Nobody removes another member's memory")
            let gone = try await ada.remove(PartyServer.Memory.self, id: "memory-ada", in: made.id)
            XCTAssertEqual(gone?.title, "")
            XCTAssertNil(gone?.photo)
            XCTAssertNotNil(gone?.deletedAt)
            let shell = try await bora.changes(in: made.id, since: 5)
            XCTAssertEqual(shell?.memories.map(\.id), ["memory-ada"])
            XCTAssertEqual(shell?.comments.map(\.text), [""], "Its comments go with it")
            let already = try await ada.remove(PartyServer.Memory.self, id: "memory-ada", in: made.id)
            XCTAssertNil(already)
            do {
                _ = try await bora.remove(PartyServer.Player.self, id: "player-guest", in: made.id)
                XCTFail("A member's own player should stay")
            } catch let error as ServerError {
                guard case .refused(_, let code, _) = error else { return XCTFail("\(error)") }
                XCTAssertEqual(code, "23514")
            }

            // Leaving: the player stays as a guest, the party is out of reach.
            try await bora.removeMember(b, from: made.id)
            let out = try await bora.changes(in: made.id, since: 0)
            XCTAssertNil(out)
            let left: PartyServer.Player? = try await ada.row(id: "player-guest", in: made.id)
            XCTAssertNil(left?.profileID)
            XCTAssertEqual(left?.name, "Bora")
            let used = try await ada.photosInUse([name(full, "heic"), name(thumb, "heic"), "nobody.heic"], in: made.id)
            XCTAssertEqual(used, [], "The memory that showed them is gone")

            // The founder closes it; a second party is kept in step by two phones.
            try await ada.closeParty(made.id)
            let closed = try await ada.parties()
            XCTAssertEqual(closed, [])
            try await twoPhones(ada, bora)

            // An account that goes takes the photos of its own memories with it, and no others.
            let last = try await ada.createParty(title: "Sunday")
            _ = try await bora.joinParty(invite: last.invite)
            let hers = bytes(20_000), his = bytes(21_000), hisSmall = bytes(3_000)
            try await ada.addPhoto(hers, name: name(hers, "heic"), contentType: "image/heic", to: last.id)
            try await bora.addPhoto(his, name: name(his, "heic"), contentType: "image/heic", to: last.id)
            try await bora.addPhoto(hisSmall, name: name(hisSmall, "heic"), contentType: "image/heic", to: last.id)
            let now = Date()
            _ = try await ada.store(PartyServer.Memory(partyID: last.id, id: "memory-hers", authorID: a, date: now, winner: "Ada", photo: name(hers, "heic"), createdAt: now, modifiedAt: now), over: nil)
            _ = try await bora.store(PartyServer.Memory(partyID: last.id, id: "memory-his", authorID: b, date: now, winner: "Bora", photo: name(his, "heic"), thumb: name(hisSmall, "heic"), createdAt: now, modifiedAt: now), over: nil)
            _ = try await bora.store(PartyServer.Memory(partyID: last.id, id: "memory-same", authorID: b, date: now, winner: "Bora", photo: name(hers, "heic"), createdAt: now, modifiedAt: now), over: nil)
            try await bora.deleteAccount()
            let kept = try await ada.photos(in: last.id)
            XCTAssertEqual(kept, [name(hers, "heic")], "The picture another member's memory shows stays")
            let remaining = try await ada.changes(in: last.id, since: 0)?.memories ?? []
            XCTAssertEqual(remaining.filter { $0.deletedAt != nil }.map(\.id).sorted(), ["memory-his", "memory-same"])
            XCTAssertEqual(remaining.first { $0.id == "memory-hers" }?.photo, name(hers, "heic"))
        } catch {
            XCTFail("\(error)")
        }

        // Cleaning up, whatever happened above.
        do {
            if await bora.session != nil { try await bora.deleteAccount() }
            try await ada.deleteAccount()
        } catch {
            XCTFail("The accounts were not deleted: \(error)")
        }
        let signedOut = await ada.session
        XCTAssertNil(signedOut)
        XCTAssertNil(vault.load())
        do {
            try await ada.signIn(email: "check-a@example.com", password: password)
            XCTFail("A deleted account should no longer sign in")
        } catch let error as ServerError {
            guard case .refused(let status, _, _) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(status, 400)
        }
        if let party {
            // The folder is checked by whoever runs this: nobody is left who may list it.
            print("Checked party \(party)")
        }
    }
}
