import XCTest
@testable import BoardCore

/// Answers in the server's place and remembers what it was asked.
final class FakeWire: @unchecked Sendable {
    struct Asked {
        var method: String
        var path: String
        var query: [String: String]
        var headers: [String: String]
        var body: Data?

        var fields: [String: JSONValue] {
            if case .object(let fields)? = body.flatMap(JSONValue.init(data:)) { return fields }
            return [:]
        }
    }

    private let lock = NSLock()
    private var log: [Asked] = []
    private var answers: [(Asked) throws -> (Int, String)?] = []

    var asked: [Asked] {
        lock.lock()
        defer { lock.unlock() }
        return log
    }

    /// The first rule that answers wins; the latest rule is asked first.
    func when(_ rule: @escaping (Asked) throws -> (Int, String)?) {
        lock.lock()
        defer { lock.unlock() }
        answers.insert(rule, at: 0)
    }

    func when(_ method: String, _ path: String, _ status: Int = 200, _ body: String) {
        when { $0.method == method && $0.path.hasSuffix(path) ? (status, body) : nil }
    }

    private func note(_ asked: Asked) -> [(Asked) throws -> (Int, String)?] {
        lock.lock()
        defer { lock.unlock() }
        log.append(asked)
        return answers
    }

    var wire: PartyServer.Wire {
        { [self] request in
            let parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            let query = Dictionary((parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
            let asked = Asked(method: request.httpMethod ?? "GET", path: parts.path, query: query,
                              headers: request.allHTTPHeaderFields ?? [:], body: request.httpBody)
            for rule in note(asked) {
                if let (status, body) = try rule(asked) {
                    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
                }
            }
            return (Data("{\"message\":\"Nothing answers \(asked.method) \(asked.path)\"}".utf8),
                    HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
        }
    }
}

final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date(timeIntervalSince1970: 1_800_000_000)
    /// Ahead of the real time by what has been passed, where the real time matters.
    private let real: Bool
    private var ahead: TimeInterval = 0

    init(real: Bool = false) { self.real = real }

    var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return real ? Date().addingTimeInterval(ahead) : time
    }

    func pass(_ seconds: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        time += seconds
        ahead += seconds
    }
}

final class PartyServerTests: XCTestCase {
    private let place = PartyServer.Place(url: URL(string: "https://party.example")!, key: "the-app-key")
    private let party = "0b0f6e0c-7a44-4a3e-9d0a-5f0c2f6f1a11"
    private let me = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"

    private func token(_ name: String) -> String {
        "{\"access_token\":\"\(name)\",\"refresh_token\":\"renew-\(name)\",\"expires_in\":3600,\"token_type\":\"bearer\",\"user\":{\"id\":\"\(me.uppercased())\"}}"
    }

    private func signedIn(_ fake: FakeWire, _ clock: Clock = Clock(), vault: MemoryVault = MemoryVault()) -> PartyServer {
        vault.save(.init(accessToken: "first", refreshToken: "renew-first", expiresAt: clock.now.addingTimeInterval(3600), userID: me))
        return PartyServer(place: place, vault: vault, wire: fake.wire, now: { clock.now })
    }

    private func playerRow(seq: Int, name: String = "Ada") -> String {
        "{\"party_id\":\"\(party)\",\"id\":\"player-ada\",\"profile_id\":null,\"name\":\"\(name)\",\"photo\":null,"
            + "\"created_at\":\"2026-12-30T20:15:00+00:00\",\"modified_at\":\"2026-12-30T20:15:00.25+00:00\",\"seq\":\(seq),\"deleted_at\":null}"
    }

    private var ada: PartyServer.Player {
        .init(partyID: party, id: "player-ada", name: "Ada", createdAt: Date(timeIntervalSince1970: 1_800_000_000), modifiedAt: Date(timeIntervalSince1970: 1_800_000_000))
    }

    // MARK: Times

    func testATimeKeepsItsMillionths() throws {
        let time = Date(timeIntervalSince1970: 1_798_665_825.123456)
        XCTAssertEqual(Stamp.string(time), "2026-12-30T21:23:45.123456Z")
        XCTAssertEqual(try XCTUnwrap(Stamp.date(Stamp.string(time))).timeIntervalSince1970, time.timeIntervalSince1970, accuracy: 0.000_001)
        XCTAssertEqual(Stamp.string(Date(timeIntervalSince1970: 1_798_665_825)), "2026-12-30T21:23:45.000000Z")
        // Before 1970 the fraction still counts forward.
        XCTAssertEqual(Stamp.string(Date(timeIntervalSince1970: -0.25)), "1969-12-31T23:59:59.750000Z")
    }

    func testTheServersWaysOfWritingATimeAreAllRead() throws {
        let whole = Date(timeIntervalSince1970: 1_798_665_825)
        XCTAssertEqual(Stamp.date("2026-12-30T21:23:45+00:00"), whole)
        XCTAssertEqual(Stamp.date("2026-12-30T21:23:45Z"), whole)
        XCTAssertEqual(Stamp.date("2026-12-31T00:23:45+03:00"), whole)
        XCTAssertEqual(try XCTUnwrap(Stamp.date("2026-12-30T21:23:45.5+00:00")).timeIntervalSince(whole), 0.5, accuracy: 0.000_001)
        XCTAssertEqual(try XCTUnwrap(Stamp.date("2026-12-30T21:23:45.123456+00:00")).timeIntervalSince(whole), 0.123456, accuracy: 0.000_001)
        XCTAssertEqual(try XCTUnwrap(Stamp.date("2026-12-30T21:23:45.123Z")).timeIntervalSince(whole), 0.123, accuracy: 0.000_001)
        XCTAssertNil(Stamp.date("yesterday"))
        XCTAssertNil(Stamp.date("2026-12-30T21:23:45.Z"))
        XCTAssertNil(Stamp.date(""))
    }

    // MARK: What is sent and read

    func testAnyJSONComesBackAsItWent() throws {
        let scores = Data("{\"players\":[\"Ada\",\"Guest\"],\"rounds\":[[10,7],[3.5,-2]],\"done\":true,\"note\":null}".utf8)
        let value = try XCTUnwrap(JSONValue(data: scores))
        XCTAssertEqual(String(decoding: value.data, as: UTF8.self), "{\"done\":true,\"note\":null,\"players\":[\"Ada\",\"Guest\"],\"rounds\":[[10,7],[3.5,-2]]}")
        XCTAssertEqual(JSONValue(data: value.data), value)
        XCTAssertNil(JSONValue(data: Data("not json".utf8)))
    }

    func testAnEmptiedFieldIsSentAsEmpty() throws {
        let sent = try XCTUnwrap(JSONValue(data: try Coding.encoder.encode(ada)))
        guard case .object(let fields) = sent else { return XCTFail("A row is sent as an object") }
        XCTAssertEqual(fields["photo"], .null)
        XCTAssertEqual(fields["profile_id"], .null)
        XCTAssertEqual(fields["party_id"], .string(party))
        XCTAssertEqual(fields["created_at"], .string("2027-01-15T08:00:00.000000Z"))
        XCTAssertNil(fields["seq"], "The count is the server's")
        XCTAssertNil(fields["deleted_at"], "A change does not bring back what is gone")
    }

    func testAMemoryIsReadAsTheServerWritesIt() throws {
        let row = """
        {"party_id":"\(party)","id":"memory-1","author_id":"\(me)","author_name":"Ada","date":"2026-12-30T19:00:00+00:00",
         "winner":"Ada","winner_id":"player-ada","players":["Ada","Guest"],"player_ids":["player-ada","player-guest"],
         "title":"A long night","note":"","photo":"3f2a.heic","thumb":"9c1d.heic","board":null,"game":"flip7",
         "scores":{"rounds":[[10,7]]},"created_at":"2026-12-30T20:15:00.123456+00:00","modified_at":"2026-12-30T20:15:00.123456+00:00",
         "seq":3,"deleted_at":null}
        """
        let memory = try Coding.decoder.decode(PartyServer.Memory.self, from: Data(row.utf8))
        XCTAssertEqual(memory.playerIDs, ["player-ada", "player-guest"])
        XCTAssertEqual(memory.scores, .object(["rounds": .array([.array([.number(10), .number(7)])])]))
        XCTAssertNil(memory.board)
        XCTAssertEqual(memory.seq, 3)
        XCTAssertNil(memory.deletedAt)

        let sent = try XCTUnwrap(JSONValue(data: try Coding.encoder.encode(memory)))
        guard case .object(let fields) = sent else { return XCTFail("A row is sent as an object") }
        XCTAssertEqual(fields["board"], .null)
        XCTAssertEqual(fields["player_ids"], .array([.string("player-ada"), .string("player-guest")]))
        XCTAssertEqual(fields["modified_at"], .string("2026-12-30T20:15:00.123456Z"))
    }

    // MARK: Signing in

    func testSigningInHandsOverWhatTheSignInWindowGave() async throws {
        let fake = FakeWire(), vault = MemoryVault(), clock = Clock()
        fake.when("POST", "/auth/v1/token", 200, token("fresh"))
        let server = PartyServer(place: place, vault: vault, wire: fake.wire, now: { clock.now })
        let session = try await server.signIn(.google, idToken: "from-google", nonce: "raw-nonce")

        let asked = try XCTUnwrap(fake.asked.first)
        XCTAssertEqual(asked.query["grant_type"], "id_token")
        XCTAssertEqual(asked.fields, ["provider": .string("google"), "id_token": .string("from-google"), "nonce": .string("raw-nonce")])
        XCTAssertEqual(asked.headers["apikey"], "the-app-key")
        XCTAssertNil(asked.headers["Authorization"])
        XCTAssertEqual(session.userID, me, "Ids are kept in small letters, as the server writes them")
        XCTAssertEqual(session.expiresAt, clock.now.addingTimeInterval(3600))
        XCTAssertEqual(vault.load(), session, "The session is kept for the next launch")
    }

    func testAppleSendsNoNonceWhenItHasNone() async throws {
        let fake = FakeWire()
        fake.when("POST", "/auth/v1/token", 200, token("fresh"))
        let server = PartyServer(place: place, vault: MemoryVault(), wire: fake.wire)
        try await server.signIn(.apple, idToken: "from-apple", nonce: nil)
        XCTAssertEqual(fake.asked.first?.fields, ["provider": .string("apple"), "id_token": .string("from-apple")])
    }

    func testAWrongSignInLeavesNobodySignedIn() async throws {
        let fake = FakeWire(), vault = MemoryVault()
        fake.when("POST", "/auth/v1/token", 400, "{\"code\":400,\"error_code\":\"invalid_credentials\",\"msg\":\"Invalid login credentials\"}")
        let server = PartyServer(place: place, vault: vault, wire: fake.wire)
        do {
            try await server.signIn(email: "check-a@example.com", password: "wrong")
            XCTFail("It should have been refused")
        } catch {
            XCTAssertEqual(error as? ServerError, .refused(status: 400, code: "invalid_credentials", message: "Invalid login credentials"))
        }
        XCTAssertNil(vault.load())
        let session = await server.session
        XCTAssertNil(session)
    }

    func testNothingIsAskedWithoutASession() async throws {
        let fake = FakeWire()
        let server = PartyServer(place: place, vault: MemoryVault(), wire: fake.wire)
        do {
            _ = try await server.parties()
            XCTFail("It should have been refused")
        } catch {
            XCTAssertEqual(error as? ServerError, .signedOut)
        }
        XCTAssertTrue(fake.asked.isEmpty)
    }

    func testASessionFromTheLastLaunchIsUsed() async throws {
        let fake = FakeWire()
        fake.when("GET", "/rest/v1/parties", 200, "[]")
        let server = signedIn(fake)
        _ = try await server.parties()
        XCTAssertEqual(fake.asked.first?.headers["Authorization"], "Bearer first")
        XCTAssertEqual(fake.asked.first?.headers["apikey"], "the-app-key")
    }

    func testATokenIsRenewedBeforeItRunsOutAndOnlyOnce() async throws {
        let fake = FakeWire(), clock = Clock(), vault = MemoryVault()
        fake.when("GET", "/rest/v1/parties", 200, "[]")
        fake.when("POST", "/auth/v1/token", 200, token("second"))
        let server = signedIn(fake, clock, vault: vault)
        clock.pass(3600 - 30)

        async let one = server.parties()
        async let two = server.parties()
        async let three = server.parties()
        _ = try await (one, two, three)

        let renewals = fake.asked.filter { $0.path.hasSuffix("/auth/v1/token") }
        XCTAssertEqual(renewals.count, 1)
        XCTAssertEqual(renewals.first?.query["grant_type"], "refresh_token")
        XCTAssertEqual(renewals.first?.fields, ["refresh_token": .string("renew-first")])
        XCTAssertEqual(fake.asked.filter { $0.path.hasSuffix("/parties") }.map { $0.headers["Authorization"] }, Array(repeating: "Bearer second", count: 3))
        XCTAssertEqual(vault.load()?.refreshToken, "renew-second")
    }

    func testATokenTheServerNoLongerTakesIsRenewedAndTheRequestSentAgain() async throws {
        let fake = FakeWire()
        fake.when { $0.path.hasSuffix("/parties") ? ($0.headers["Authorization"] == "Bearer second" ? (200, "[]") : (401, "{\"message\":\"JWT expired\"}")) : nil }
        fake.when("POST", "/auth/v1/token", 200, token("second"))
        let server = signedIn(fake)
        let parties = try await server.parties()
        XCTAssertEqual(parties, [])
        XCTAssertEqual(fake.asked.map(\.path), ["/rest/v1/parties", "/auth/v1/token", "/rest/v1/parties"])
    }

    func testASessionTheServerWillNotRenewIsForgotten() async throws {
        let fake = FakeWire(), clock = Clock(), vault = MemoryVault()
        fake.when("POST", "/auth/v1/token", 400, "{\"error_code\":\"refresh_token_not_found\",\"msg\":\"Invalid Refresh Token\"}")
        let server = signedIn(fake, clock, vault: vault)
        clock.pass(4000)
        do {
            _ = try await server.parties()
            XCTFail("It should have been refused")
        } catch {
            XCTAssertEqual(error as? ServerError, .signedOut)
        }
        XCTAssertNil(vault.load())
    }

    func testNoConnectionSignsNobodyOut() async throws {
        let fake = FakeWire(), clock = Clock(), vault = MemoryVault()
        fake.when { _ in throw URLError(.notConnectedToInternet) }
        let server = signedIn(fake, clock, vault: vault)
        clock.pass(4000)
        do {
            _ = try await server.parties()
            XCTFail("It should have failed")
        } catch {
            XCTAssertEqual(error as? ServerError, .offline)
            XCTAssertEqual((error as? ServerError)?.isPassing, true)
        }
        XCTAssertEqual(vault.load()?.refreshToken, "renew-first", "The session waits for the connection")
    }

    func testABusyServerSignsNobodyOut() async throws {
        let fake = FakeWire(), clock = Clock(), vault = MemoryVault()
        fake.when("POST", "/auth/v1/token", 503, "busy")
        let server = signedIn(fake, clock, vault: vault)
        clock.pass(4000)
        do {
            _ = try await server.parties()
            XCTFail("It should have failed")
        } catch {
            XCTAssertEqual((error as? ServerError)?.isPassing, true)
        }
        XCTAssertNotNil(vault.load())
    }

    func testSigningOutForgetsTheSessionEvenWithoutAConnection() async throws {
        let fake = FakeWire(), vault = MemoryVault()
        fake.when { _ in throw URLError(.timedOut) }
        let server = signedIn(fake, vault: vault)
        await server.signOut()
        XCTAssertNil(vault.load())
        XCTAssertEqual(fake.asked.first?.path, "/auth/v1/logout")
    }

    // MARK: Rows

    func testANewRowIsAdded() async throws {
        let fake = FakeWire()
        fake.when("POST", "/rest/v1/players", 201, "[\(playerRow(seq: 1))]")
        let stored = try await signedIn(fake).store(ada, over: nil)
        guard case .stored(let row) = stored else { return XCTFail("\(stored)") }
        XCTAssertEqual(row.seq, 1)
        XCTAssertEqual(row.modifiedAt.timeIntervalSince(row.createdAt), 0.25, accuracy: 0.000_001)
        XCTAssertEqual(fake.asked.first?.headers["Prefer"], "return=representation")
        XCTAssertEqual(fake.asked.first?.headers["Content-Type"], "application/json")
    }

    func testAChangeSaysWhichVersionItWasMadeOn() async throws {
        let fake = FakeWire()
        fake.when("PATCH", "/rest/v1/players", 200, "[\(playerRow(seq: 8))]")
        let stored = try await signedIn(fake).store(ada, over: 4)
        guard case .stored(let row) = stored else { return XCTFail("\(stored)") }
        XCTAssertEqual(row.seq, 8)
        XCTAssertEqual(fake.asked.first?.query, ["party_id": "eq." + party, "id": "eq.player-ada", "seq": "eq.4"])
    }

    func testAChangeMadeOnAnOlderVersionBringsTheNewerOneBack() async throws {
        let fake = FakeWire()
        fake.when("PATCH", "/rest/v1/players", 200, "[]")
        fake.when("GET", "/rest/v1/players", 200, "[\(playerRow(seq: 9, name: "Ada L."))]")
        let stored = try await signedIn(fake).store(ada, over: 4)
        guard case .stale(let row?) = stored else { return XCTFail("\(stored)") }
        XCTAssertEqual(row.name, "Ada L.")
        XCTAssertEqual(row.seq, 9)
    }

    func testAChangeTheRulesRefuseIsToldApartFromAnOldOne() async throws {
        let fake = FakeWire()
        fake.when("PATCH", "/rest/v1/players", 200, "[]")
        fake.when("GET", "/rest/v1/players", 200, "[\(playerRow(seq: 4))]")
        let stored = try await signedIn(fake).store(ada, over: 4)
        guard case .refused(let row?) = stored else { return XCTFail("\(stored)") }
        XCTAssertEqual(row.seq, 4)
    }

    func testARowThatIsThereAlreadyIsNotAddedTwice() async throws {
        let fake = FakeWire()
        fake.when("POST", "/rest/v1/players", 409, "{\"code\":\"23505\",\"message\":\"duplicate key value violates unique constraint\"}")
        fake.when("GET", "/rest/v1/players", 200, "[\(playerRow(seq: 2))]")
        let stored = try await signedIn(fake).store(ada, over: nil)
        XCTAssertEqual(stored, .stale(try Coding.decoder.decode(PartyServer.Player.self, from: Data(playerRow(seq: 2).utf8))))
    }

    func testARowTheRulesKeepOutIsRefused() async throws {
        let fake = FakeWire()
        fake.when("POST", "/rest/v1/players", 403, "{\"code\":\"42501\",\"message\":\"new row violates row-level security policy\"}")
        fake.when("GET", "/rest/v1/players", 200, "[]")
        let stored = try await signedIn(fake).store(ada, over: nil)
        XCTAssertEqual(stored, .refused(nil))
    }

    func testARowTheServerFindsWrongIsAnError() async throws {
        let fake = FakeWire()
        fake.when("POST", "/rest/v1/players", 400, "{\"code\":\"23514\",\"message\":\"violates check constraint\"}")
        do {
            _ = try await signedIn(fake).store(ada, over: nil)
            XCTFail("It should have been refused")
        } catch {
            XCTAssertEqual(error as? ServerError, .refused(status: 400, code: "23514", message: "violates check constraint"))
            XCTAssertEqual((error as? ServerError)?.isPassing, false, "Sending it again would not help")
        }
    }

    func testRemovingLeavesAShell() async throws {
        let fake = FakeWire(), clock = Clock()
        fake.when("PATCH", "/rest/v1/comments", 200, "[{\"party_id\":\"\(party)\",\"id\":\"comment-1\",\"memory_id\":\"memory-1\",\"author_id\":null,\"author_name\":\"\",\"text\":\"\",\"created_at\":\"2026-12-30T20:15:00+00:00\",\"seq\":12,\"deleted_at\":\"2026-12-31T08:00:00+00:00\"}]")
        let gone = try await signedIn(fake, clock).remove(PartyServer.Comment.self, id: "comment-1", in: party)
        XCTAssertEqual(gone?.text, "")
        XCTAssertNotNil(gone?.deletedAt)
        XCTAssertEqual(fake.asked.first?.query, ["party_id": "eq." + party, "id": "eq.comment-1", "deleted_at": "is.null"])
        XCTAssertEqual(fake.asked.first?.fields, ["deleted_at": .string(Stamp.string(clock.now))])
    }

    func testTheRunOfChangesIsRead() async throws {
        let fake = FakeWire()
        fake.when("POST", "/rest/v1/rpc/changes", 200, "{\"seq\":230,\"upto\":204,\"players\":[\(playerRow(seq: 7))],\"memories\":[],\"comments\":[]}")
        let changes = try await signedIn(fake).changes(in: party, since: 4)
        XCTAssertEqual(changes?.seq, 230)
        XCTAssertEqual(changes?.upto, 204)
        XCTAssertEqual(changes?.players.map(\.seq), [7])
        XCTAssertEqual(fake.asked.first?.fields, ["party": .string(party), "since": .number(4)])
    }

    func testAPartyThatIsGoneHasNoChanges() async throws {
        let fake = FakeWire()
        fake.when("POST", "/rest/v1/rpc/changes", 200, "null")
        let changes = try await signedIn(fake).changes(in: party, since: 4)
        XCTAssertNil(changes)
    }

    func testParties() async throws {
        let fake = FakeWire()
        let row = "{\"id\":\"\(party)\",\"title\":\"Friday night\",\"founder\":\"\(me)\",\"invite\":\"4f1c\",\"seq\":0,\"created_at\":\"2026-12-30T20:15:00+00:00\"}"
        fake.when("POST", "/rest/v1/rpc/create_party", 200, row)
        fake.when("POST", "/rest/v1/rpc/join_party", 200, row)
        fake.when("POST", "/rest/v1/rpc/renew_invite", 200, "\"9a2b\"")
        fake.when("POST", "/rest/v1/rpc/remove_member", 204, "")
        let server = signedIn(fake)
        let made = try await server.createParty(title: "Friday night")
        XCTAssertEqual(made.invite, "4f1c")
        let joined = try await server.joinParty(invite: "4f1c")
        XCTAssertEqual(joined.id, party)
        let link = try await server.renewInvite(of: party)
        XCTAssertEqual(link, "9a2b")
        try await server.removeMember(me, from: party)
        XCTAssertEqual(fake.asked.map(\.fields), [["title": .string("Friday night")], ["token": .string("4f1c")], ["party": .string(party)],
                                                 ["party": .string(party), "member": .string(me)]])
    }

    // MARK: Photos

    func testAPhotoGoesIntoItsPartysFolderAsWhatItIs() async throws {
        let fake = FakeWire()
        fake.when("POST", "/3f2a.heic", 200, "{\"Key\":\"party/x/3f2a.heic\"}")
        try await signedIn(fake).addPhoto(Data([1, 2, 3]), name: "3f2a.heic", contentType: "image/heic", to: party)
        let asked = try XCTUnwrap(fake.asked.first)
        XCTAssertEqual(asked.path, "/storage/v1/object/party/\(party)/3f2a.heic")
        XCTAssertEqual(asked.headers["Content-Type"], "image/heic")
        XCTAssertEqual(asked.body, Data([1, 2, 3]))
    }

    func testAPhotoThatIsThereAlreadyIsNoError() async throws {
        let fake = FakeWire()
        fake.when("POST", "/3f2a.heic", 400, "{\"statusCode\":\"409\",\"error\":\"Duplicate\",\"message\":\"The resource already exists\"}")
        try await signedIn(fake).addPhoto(Data([1, 2, 3]), name: "3f2a.heic", contentType: "image/heic", to: party)
    }

    func testAPhotoTheRulesKeepOutIsAnError() async throws {
        let fake = FakeWire()
        fake.when("POST", "/3f2a.heic", 400, "{\"statusCode\":\"403\",\"error\":\"Unauthorized\",\"message\":\"new row violates row-level security policy\"}")
        do {
            try await signedIn(fake).addPhoto(Data([1, 2, 3]), name: "3f2a.heic", contentType: "image/heic", to: party)
            XCTFail("It should have been refused")
        } catch {
            XCTAssertEqual(error as? ServerError, .refused(status: 403, code: "Unauthorized", message: "new row violates row-level security policy"))
        }
    }

    func testTheServicesWaysOfSayingNoAreAllRead() {
        XCTAssertEqual(PartyServer.refusal(404, Data("{\"code\":\"PGRST116\",\"message\":\"No rows\",\"details\":null}".utf8)), .refused(status: 404, code: "PGRST116", message: "No rows"))
        XCTAssertEqual(PartyServer.refusal(422, Data("{\"code\":422,\"error_code\":\"provider_disabled\",\"msg\":\"Provider is not enabled\"}".utf8)), .refused(status: 422, code: "provider_disabled", message: "Provider is not enabled"))
        XCTAssertEqual(PartyServer.refusal(400, Data("{\"statusCode\":\"413\",\"error\":\"Payload too large\",\"message\":\"The object exceeded the maximum allowed size\"}".utf8)), .refused(status: 413, code: "Payload too large", message: "The object exceeded the maximum allowed size"))
        XCTAssertEqual(PartyServer.refusal(502, Data("<html>Bad gateway</html>".utf8)), .refused(status: 502, code: nil, message: "<html>Bad gateway</html>"))
    }

    func testClosingAPartyRemovesItsPhotosFirst() async throws {
        let fake = FakeWire()
        fake.when("POST", "/storage/v1/object/list/party", 200, "[{\"name\":\"3f2a.heic\"},{\"name\":\"9c1d.heic\"}]")
        fake.when("DELETE", "/storage/v1/object/party", 200, "[]")
        fake.when("POST", "/rest/v1/rpc/remove_member", 204, "")
        try await signedIn(fake).closeParty(party)
        XCTAssertEqual(fake.asked.map(\.path), ["/storage/v1/object/list/party", "/storage/v1/object/party", "/rest/v1/rpc/remove_member"])
        XCTAssertEqual(fake.asked[1].fields, ["prefixes": .array([.string(party + "/3f2a.heic"), .string(party + "/9c1d.heic")])])
        XCTAssertEqual(fake.asked[2].fields, ["party": .string(party), "member": .string(me)])
    }

    func testDeletingAnAccountRemovesThePhotosOfThePartiesItFounded() async throws {
        let fake = FakeWire(), vault = MemoryVault()
        let other = "1c1c1c1c-0000-4000-8000-000000000001", bora = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        // In the party of someone else: two memories of its own, one of them with a picture
        // another member's memory shows too, and one that carries the picture of a face.
        fake.when("GET", "/rest/v1/memories", 200, "[{\"author_id\":\"\(me)\",\"photo\":\"mine.heic\",\"thumb\":\"mine-small.heic\"},"
            + "{\"author_id\":\"\(me)\",\"photo\":\"both.heic\",\"thumb\":\"face.heic\"},"
            + "{\"author_id\":\"\(bora)\",\"photo\":\"both.heic\",\"thumb\":\"theirs-small.heic\"},"
            + "{\"author_id\":null,\"photo\":\"old.heic\",\"thumb\":null}]")
        fake.when("GET", "/rest/v1/players", 200, "[{\"photo\":\"face.heic\"}]")
        fake.when("GET", "/rest/v1/parties", 200, "[{\"id\":\"\(party)\",\"title\":\"Mine\",\"founder\":\"\(me)\",\"invite\":\"a\",\"seq\":3},"
            + "{\"id\":\"\(other)\",\"title\":\"Theirs\",\"founder\":\"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb\",\"invite\":\"b\",\"seq\":9}]")
        fake.when("POST", "/storage/v1/object/list/party", 200, "[{\"name\":\"3f2a.heic\"}]")
        fake.when("DELETE", "/storage/v1/object/party", 200, "[]")
        fake.when("POST", "/rest/v1/rpc/delete_account", 204, "")
        try await signedIn(fake, vault: vault).deleteAccount()

        XCTAssertEqual(fake.asked.map(\.path), ["/rest/v1/parties", "/storage/v1/object/list/party", "/storage/v1/object/party",
                                                "/rest/v1/memories", "/rest/v1/players", "/storage/v1/object/party", "/rest/v1/rpc/delete_account"])
        XCTAssertEqual(fake.asked[1].fields["prefix"], .string(party + "/"), "The whole folder only of the party that closes")
        XCTAssertEqual(fake.asked[3].query["party_id"], "eq." + other)
        XCTAssertEqual(fake.asked[5].fields, ["prefixes": .array([.string(other + "/mine-small.heic"), .string(other + "/mine.heic")])],
                       "In another's party only what its own memories alone show")
        XCTAssertNil(vault.load())
    }
}
