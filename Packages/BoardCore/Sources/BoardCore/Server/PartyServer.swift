import Foundation

/// Why the server did not do what it was asked.
public enum ServerError: Error, Equatable {
    /// Nobody is signed in, or the server no longer takes the session.
    case signedOut
    /// No answer: no connection, most likely. What was asked can be asked again.
    case offline
    /// The server answered no. `code` is its own word for why, where it gave one.
    case refused(status: Int, code: String?, message: String)

    /// Asking again later could go differently: the server was busy or broken, not unwilling.
    public var isPassing: Bool {
        switch self {
        case .offline: return true
        case .signedOut: return false
        case .refused(let status, _, _): return status == 408 || status == 429 || status >= 500
        }
    }
}

/// Where a session is kept between launches. The app keeps it in the keychain.
public protocol SessionVault: Sendable {
    func load() -> PartyServer.Session?
    func save(_ session: PartyServer.Session?)
}

/// A session kept only while the app runs: for the tests.
public final class MemoryVault: SessionVault, @unchecked Sendable {
    private let lock = NSLock()
    private var session: PartyServer.Session?

    public init(_ session: PartyServer.Session? = nil) { self.session = session }

    public func load() -> PartyServer.Session? {
        lock.lock()
        defer { lock.unlock() }
        return session
    }

    public func save(_ session: PartyServer.Session?) {
        lock.lock()
        defer { lock.unlock() }
        self.session = session
    }
}

/// The server a party lives on, as a phone talks to it: who is signed in, the party's
/// rows and its photos. It keeps nothing but the session; what the party holds stays
/// in the phone's own store, and the rules of who may write what are the server's.
public actor PartyServer {
    /// Which server, and the key that says which app is asking. The key is no secret:
    /// it lets nobody read anything until they are signed in.
    public struct Place: Sendable {
        public var url: URL
        public var key: String

        public init(url: URL, key: String) {
            self.url = url
            self.key = key
        }
    }

    public struct Session: Codable, Equatable, Sendable {
        public var accessToken: String
        public var refreshToken: String
        public var expiresAt: Date
        /// The account's id: the same as its profile's.
        public var userID: String

        public init(accessToken: String, refreshToken: String, expiresAt: Date, userID: String) {
            self.accessToken = accessToken
            self.refreshToken = refreshToken
            self.expiresAt = expiresAt
            self.userID = userID
        }
    }

    public enum Provider: String, Sendable {
        case apple, google
    }

    /// How a request travels. The tests answer in the server's place.
    public typealias Wire = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    public static let overTheNetwork: Wire = { request in
        let (data, answer) = try await URLSession.shared.data(for: request)
        guard let answer = answer as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, answer)
    }

    /// The folder of the storage every party's photos are in, one folder each.
    static let bucket = "party"

    private let place: Place
    private let vault: SessionVault
    private let wire: Wire
    private let now: @Sendable () -> Date
    public private(set) var session: Session?
    private var renewing: Task<Session, Error>?

    public init(place: Place, vault: SessionVault, wire: @escaping Wire = PartyServer.overTheNetwork,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.place = place
        self.vault = vault
        self.wire = wire
        self.now = now
        self.session = vault.load()
    }

    // MARK: Signing in

    /// Signs in with what Apple's or Google's own sign-in window handed the phone.
    /// `nonce` is the one the window was opened with, as it was before hashing.
    @discardableResult
    public func signIn(_ provider: Provider, idToken: String, nonce: String?) async throws -> Session {
        var fields = ["provider": provider.rawValue, "id_token": idToken]
        fields["nonce"] = nonce
        return try await grant("id_token", fields)
    }

    /// For the checks only: the app's screens offer no password.
    @discardableResult
    public func signIn(email: String, password: String) async throws -> Session {
        try await grant("password", ["email": email, "password": password])
    }

    /// Forgets the session on this phone, and tells the server when it can be reached.
    public func signOut() async {
        _ = try? await call("POST", "/auth/v1/logout", query: [("scope", "local")])
        keep(nil)
    }

    /// The account, its profile, its comments and the memories it shared go; a party it
    /// founded closes. The photos go first, while the account can still reach them: all
    /// of a party it founded, and in the other parties those of its own memories.
    public func deleteAccount() async throws {
        if let me = session?.userID {
            for party in try await parties() {
                let names = party.founder == me ? try await photos(in: party.id) : try await photosOnlyMine(in: party.id, me: me)
                try await removePhotos(names, in: party.id)
            }
        }
        _ = try await rpc("delete_account", [:])
        keep(nil)
    }

    /// The files only this account's memories show. A picture another member's memory
    /// shows too stays, and so do the faces: the players stay on the roster.
    private func photosOnlyMine(in party: String, me: String) async throws -> [String] {
        struct Shown: Decodable {
            var author_id: String?
            var photo: String?
            var thumb: String?
        }
        let memories = try decode([Shown].self, try await call("GET", "/rest/v1/memories", query: [("party_id", "eq." + party), ("select", "author_id,photo,thumb"), ("photo", "not.is.null")]))
        let faces = try decode([Shown].self, try await call("GET", "/rest/v1/players", query: [("party_id", "eq." + party), ("select", "photo"), ("photo", "not.is.null")]))
        func names(_ rows: [Shown]) -> Set<String> { Set(rows.flatMap { [$0.photo, $0.thumb].compactMap { $0 } }) }
        return names(memories.filter { $0.author_id == me }).subtracting(names(memories.filter { $0.author_id != me })).subtracting(names(faces)).sorted()
    }

    // MARK: The profile

    /// Nil until the account has said who it is.
    public func profile() async throws -> Profile? {
        let data = try await call("GET", "/rest/v1/profiles", query: [("select", "id,name,photo")])
        return try decode([Profile].self, data).first
    }

    @discardableResult
    public func saveProfile(name: String, photo: String?) async throws -> Profile {
        guard let me = session?.userID else { throw ServerError.signedOut }
        let body = try Coding.encoder.encode(["id": JSONValue.string(me), "name": .string(name),
                                              "photo": photo.map(JSONValue.string) ?? .null,
                                              "modified_at": .string(Stamp.string(now()))])
        let data = try await call("POST", "/rest/v1/profiles", query: [("on_conflict", "id")], body: body,
                                  prefer: "resolution=merge-duplicates,return=representation")
        guard let saved = try decode([Profile].self, data).first else { throw ServerError.refused(status: 200, code: nil, message: "No profile came back") }
        return saved
    }

    // MARK: Parties

    /// The parties this account is in.
    public func parties() async throws -> [Party] {
        let data = try await call("GET", "/rest/v1/parties", query: [("select", "id,title,founder,invite,seq"), ("order", "created_at")])
        return try decode([Party].self, data)
    }

    public func createParty(title: String) async throws -> Party {
        try decode(Party.self, try await rpc("create_party", ["title": .string(title)]))
    }

    /// Joins with what an invitation link carries. Joining twice changes nothing.
    public func joinParty(invite: String) async throws -> Party {
        try decode(Party.self, try await rpc("join_party", ["token": .string(invite)]))
    }

    /// The old link stops working. Only the founder may.
    public func renewInvite(of party: String) async throws -> String {
        try decode(String.self, try await rpc("renew_invite", ["party": .string(party)]))
    }

    /// The ids of the accounts in a party.
    public func members(of party: String) async throws -> [String] {
        struct Member: Decodable { var profile_id: String }
        let data = try await call("GET", "/rest/v1/members", query: [("party_id", "eq." + party), ("select", "profile_id"), ("order", "joined_at")])
        return try decode([Member].self, data).map(\.profile_id)
    }

    /// The founder takes a member out, or a member leaves. Their player stays as a guest.
    public func removeMember(_ member: String, from party: String) async throws {
        _ = try await rpc("remove_member", ["party": .string(party), "member": .string(member)])
    }

    /// The founder closes a party for everyone: its photos first, then its rows.
    public func closeParty(_ party: String) async throws {
        guard let me = session?.userID else { throw ServerError.signedOut }
        try await removePhotos(try await photos(in: party), in: party)
        try await removeMember(me, from: party)
    }

    // MARK: Rows

    /// What changed after `since`. Nil when the party is gone or this account is not in it.
    public func changes(in party: String, since: Int) async throws -> Changes? {
        try decode(Changes?.self, try await rpc("changes", ["party": .string(party), "since": .number(Double(since))]))
    }

    public func row<Row: PartyRow>(_ type: Row.Type = Row.self, id: String, in party: String) async throws -> Row? {
        let data = try await call("GET", "/rest/v1/" + Row.table, query: [("party_id", "eq." + party), ("id", "eq." + id)])
        return try decode([Row].self, data).first
    }

    /// Writes a row. `seq` is the version the change was made on; nil for a row the
    /// party has not seen. A change made on an older version changes nothing.
    /// `reviving` brings back a row that was removed: shared, taken back, shared again.
    public func store<Row: PartyRow>(_ row: Row, over seq: Int?, reviving: Bool) async throws -> Stored<Row> {
        var body = try Coding.encoder.encode(row)
        if reviving, case .object(var fields)? = JSONValue(data: body) {
            fields["deleted_at"] = .null
            body = try Coding.encoder.encode(fields)
        }
        do {
            if let seq {
                let data = try await call("PATCH", "/rest/v1/" + Row.table,
                                          query: [("party_id", "eq." + row.partyID), ("id", "eq." + row.id), ("seq", "eq.\(seq)")],
                                          body: body, prefer: "return=representation")
                if let stored = try decode([Row].self, data).first { return .stored(stored) }
                // Nothing was written: either the row has moved on, or the rules say no.
                let current: Row? = try await self.row(id: row.id, in: row.partyID)
                return current?.seq == seq ? .refused(current) : .stale(current)
            }
            let data = try await call("POST", "/rest/v1/" + Row.table, body: body, prefer: "return=representation")
            guard let stored = try decode([Row].self, data).first else { return .refused(nil) }
            return .stored(stored)
        } catch ServerError.refused(let status, let code, _) where seq == nil && (status == 409 || code == "23505") {
            // It is there already: an earlier try whose answer was lost, or another phone's.
            return .stale(try await self.row(id: row.id, in: row.partyID))
        } catch ServerError.refused(let status, let code, _) where status == 403 || code == "42501" {
            return .refused(try await self.row(id: row.id, in: row.partyID))
        }
    }

    /// Removes a row: its content goes and an empty shell stays. Nil when nothing was
    /// removed: it was gone already, or the rules say no.
    @discardableResult
    public func remove<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row? {
        let body = try Coding.encoder.encode(["deleted_at": now()])
        let data = try await call("PATCH", "/rest/v1/" + Row.table,
                                  query: [("party_id", "eq." + party), ("id", "eq." + id), ("deleted_at", "is.null")],
                                  body: body, prefer: "return=representation")
        return try decode([Row].self, data).first
    }

    // MARK: Photos

    /// Adds a file to the party's folder. A file that is there already is left as it is:
    /// its name is made from what is in it.
    public func addPhoto(_ data: Data, name: String, contentType: String, to party: String) async throws {
        do {
            _ = try await call("POST", photoPath(name, party), body: data, type: contentType)
        } catch ServerError.refused(let status, let code, _) where status == 409 || code == "409" || code == "Duplicate" {
            return
        }
    }

    public func photo(_ name: String, in party: String) async throws -> Data {
        try await call("GET", "/storage/v1/object/authenticated/\(Self.bucket)/\(party)/\(name)")
    }

    /// The names of the files in a party's folder.
    public func photos(in party: String) async throws -> [String] {
        struct File: Decodable { var name: String }
        var names: [String] = []
        while true {
            let body = try Coding.encoder.encode(["prefix": JSONValue.string(party + "/"), "limit": .number(1000), "offset": .number(Double(names.count))])
            let page = try decode([File].self, try await call("POST", "/storage/v1/object/list/\(Self.bucket)", body: body))
            names += page.map(\.name)
            if page.count < 1000 { return names }
        }
    }

    /// Removes files from a party's folder: whoever added them may, and the founder.
    public func removePhotos(_ names: [String], in party: String) async throws {
        for start in stride(from: 0, to: names.count, by: 100) {
            let some = names[start..<min(start + 100, names.count)].map { party + "/" + $0 }
            _ = try await call("DELETE", "/storage/v1/object/\(Self.bucket)", body: try Coding.encoder.encode(["prefixes": some]))
        }
    }

    /// Which of these files a row of the party still shows. Two memories with the same
    /// picture share one file, so a file is asked about before it is removed.
    public func photosInUse(_ names: [String], in party: String) async throws -> Set<String> {
        struct Shown: Decodable { var photo: String?; var thumb: String? }
        guard !names.isEmpty else { return [] }
        let list = "(" + names.map { "\"" + $0 + "\"" }.joined(separator: ",") + ")"
        let memories = try await call("GET", "/rest/v1/memories", query: [("party_id", "eq." + party), ("select", "photo,thumb"),
                                                                           ("or", "(photo.in.\(list),thumb.in.\(list))")])
        let players = try await call("GET", "/rest/v1/players", query: [("party_id", "eq." + party), ("select", "photo"), ("photo", "in." + list)])
        let shown = try decode([Shown].self, memories) + decode([Shown].self, players)
        return Set(shown.flatMap { [$0.photo, $0.thumb].compactMap { $0 } }).intersection(names)
    }

    private func photoPath(_ name: String, _ party: String) -> String {
        "/storage/v1/object/\(Self.bucket)/\(party)/\(name)"
    }

    // MARK: Asking

    private func rpc(_ name: String, _ arguments: [String: JSONValue]) async throws -> Data {
        try await call("POST", "/rest/v1/rpc/" + name, body: try Coding.encoder.encode(arguments))
    }

    private func decode<Answer: Decodable>(_ type: Answer.Type, _ data: Data) throws -> Answer {
        do {
            return try Coding.decoder.decode(type, from: data)
        } catch {
            throw ServerError.refused(status: 200, code: nil, message: "An answer that cannot be read: \(error)")
        }
    }

    private func keep(_ session: Session?) {
        self.session = session
        vault.save(session)
    }

    private func grant(_ kind: String, _ fields: [String: String]) async throws -> Session {
        struct Token: Decodable {
            struct User: Decodable { var id: String }
            var access_token: String
            var refresh_token: String
            var expires_in: Double
            var user: User
        }
        let data = try await call("POST", "/auth/v1/token", query: [("grant_type", kind)],
                                  body: try Coding.encoder.encode(fields), signed: false)
        let token = try decode(Token.self, data)
        let session = Session(accessToken: token.access_token, refreshToken: token.refresh_token,
                              expiresAt: now().addingTimeInterval(token.expires_in), userID: token.user.id.lowercased())
        keep(session)
        return session
    }

    /// A token the server still takes, renewed a minute before it runs out.
    private func token() async throws -> String {
        guard let session else { throw ServerError.signedOut }
        if session.expiresAt.timeIntervalSince(now()) > 60 { return session.accessToken }
        return try await renewed()
    }

    /// Several requests that find the token old renew it once between them.
    private func renewed() async throws -> String {
        if let renewing { return try await renewing.value.accessToken }
        guard let old = session else { throw ServerError.signedOut }
        let task = Task { try await grant("refresh_token", ["refresh_token": old.refreshToken]) }
        renewing = task
        defer { renewing = nil }
        do {
            return try await task.value.accessToken
        } catch let error as ServerError where !error.isPassing {
            // The server will not renew it: signed out elsewhere, or the account is gone.
            keep(nil)
            throw ServerError.signedOut
        }
    }

    private func call(_ method: String, _ path: String, query: [(String, String)] = [], body: Data? = nil,
                      type: String = "application/json", prefer: String? = nil, signed: Bool = true) async throws -> Data {
        var token = signed ? try await token() : nil
        for attempt in 0..<2 {
            var parts = URLComponents(url: place.url, resolvingAgainstBaseURL: false) ?? URLComponents()
            parts.path += path
            if !query.isEmpty { parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
            guard let url = parts.url else { throw ServerError.refused(status: 0, code: nil, message: "No such address: \(path)") }
            var request = URLRequest(url: url)
            request.httpMethod = method
            request.setValue(place.key, forHTTPHeaderField: "apikey")
            if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
            if let body {
                request.httpBody = body
                request.setValue(type, forHTTPHeaderField: "Content-Type")
            }

            let data: Data, answer: HTTPURLResponse
            do {
                (data, answer) = try await wire(request)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch {
                throw ServerError.offline
            }
            if answer.statusCode == 401, signed, attempt == 0 {
                token = try await renewed()
                continue
            }
            guard answer.statusCode < 400 else { throw Self.refusal(answer.statusCode, data) }
            return data
        }
        keep(nil)
        throw ServerError.signedOut
    }

    /// The three services each say no in their own words.
    static func refusal(_ status: Int, _ data: Data) -> ServerError {
        guard case .object(let fields)? = JSONValue(data: data) else {
            return .refused(status: status, code: nil, message: String(decoding: data.prefix(200), as: UTF8.self))
        }
        func text(_ names: String...) -> String? {
            for name in names {
                if case .string(let value)? = fields[name] { return value }
                if case .number(let value)? = fields[name] { return String(Int(value)) }
            }
            return nil
        }
        // The storage answers 400 and puts the status it means inside.
        let meant = text("statusCode").flatMap(Int.init) ?? status
        return .refused(status: meant, code: text("error_code", "code", "error"), message: text("message", "msg", "error_description") ?? "")
    }
}
