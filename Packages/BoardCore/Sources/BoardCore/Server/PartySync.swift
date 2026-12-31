import CryptoKit
import Foundation

/// What keeping a party in step asks of its server. `PartyServer` is the real one.
public protocol PartyBackend: Sendable {
    func changes(in party: String, since: Int) async throws -> PartyServer.Changes?
    func row<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row?
    func store<Row: PartyRow>(_ row: Row, over seq: Int?, reviving: Bool) async throws -> PartyServer.Stored<Row>
    func remove<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row?
    func addPhoto(_ data: Data, name: String, contentType: String, to party: String) async throws
    func photo(_ name: String, in party: String) async throws -> Data
    func removePhotos(_ names: [String], in party: String) async throws
    func photosInUse(_ names: [String], in party: String) async throws -> Set<String>
}

extension PartyBackend {
    public func store<Row: PartyRow>(_ row: Row, over seq: Int?) async throws -> PartyServer.Stored<Row> {
        try await store(row, over: seq, reviving: false)
    }
}

extension PartyServer: PartyBackend {}

/// How a photo is made ready for the party. The tests stand in for the real pressing.
public struct PartyPhotos: Sendable {
    public struct File: Equatable, Sendable {
        public var data: Data
        public var name: String
        public var contentType: String

        public init(data: Data, name: String, contentType: String) {
            self.data = data
            self.name = name
            self.contentType = contentType
        }
    }

    /// A memory's photo: the whole picture and the small one. Nil when it is no picture.
    public var memory: @Sendable (Data) -> (full: File, thumb: File)?
    /// A player's face.
    public var face: @Sendable (Data) -> File?

    public init(memory: @escaping @Sendable (Data) -> (full: File, thumb: File)?, face: @escaping @Sendable (Data) -> File?) {
        self.memory = memory
        self.face = face
    }

    #if canImport(ImageIO)
    /// Pressed by `PhotoCodec`: small, without what a camera adds, named after its bytes.
    public static let pressed = PartyPhotos(
        memory: { source in
            PhotoCodec.pair(from: source).map { (File($0.full), File($0.thumb)) }
        },
        face: { source in
            PhotoCodec.face(from: source).map(File.init)
        })
    #endif
}

#if canImport(ImageIO)
extension PartyPhotos.File {
    init(_ photo: PhotoCodec.Photo) {
        self.init(data: photo.data, name: photo.name, contentType: photo.format.contentType)
    }
}
#endif

/// What a phone remembers of a row between changes: the version it has, and which
/// files of the party are the photo it holds.
public struct PartyMeta: Codable, Equatable, Sendable {
    public var seq: Int
    /// The photo on this phone, by the mark of its bytes. While it stays the same the
    /// files below are still it, and nothing is pressed or sent again.
    public var source: String?
    public var photo: String?
    public var thumb: String?

    public init(seq: Int, source: String? = nil, photo: String? = nil, thumb: String? = nil) {
        self.seq = seq
        self.source = source
        self.photo = photo
        self.thumb = thumb
    }

    /// Nil for a row the party has not seen, and for the notes another kind of party kept.
    public init?(_ data: Data?) {
        guard let data, let read = try? JSONDecoder().decode(PartyMeta.self, from: data) else { return nil }
        self = read
    }

    public var data: Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    public static func mark(of data: Data) -> String {
        SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

/// Keeps a phone and its party on a server in step: asks what changed, sends what
/// changed here, one thing at a time and in the order it happened.
///
/// The phone's own store stays the source of what the screens show. This class holds
/// only the count it has heard up to and the list of what still has to go out, and
/// hands both to `keep` so they outlast the app.
@MainActor
public final class PartySync {
    public struct State: Codable, Equatable, Sendable {
        public var party: String
        /// The party's count this phone has heard up to.
        public var since: Int
        public var saves: [PartyKey]
        public var deletes: [PartyKey]

        public init(party: String, since: Int = 0, saves: [PartyKey] = [], deletes: [PartyKey] = []) {
            self.party = party
            self.since = since
            self.saves = saves
            self.deletes = deletes
        }
    }

    public weak var delegate: PartyTransportDelegate?
    /// Called whenever what must outlast the app changes. Nil: the party is over.
    public var keep: ((State?) -> Void)?
    /// A change the server will not take however often it is sent. It is let go.
    public var letGo: ((PartyKey, ServerError) -> Void)?
    /// The server no longer knows who this phone is. Changes wait until it does.
    public var signedOut: (() -> Void)?
    public private(set) var state: State?

    private let backend: PartyBackend
    private let photos: PartyPhotos
    private var running: Task<Void, Never>?
    private var again = false
    private var busy = false
    /// What is on its way out now, and whether it changed again meanwhile.
    private var sending: PartyKey?
    private var touched = false

    public init(backend: PartyBackend, photos: PartyPhotos) {
        self.backend = backend
        self.photos = photos
    }

    // MARK: From the app

    /// Begins with a party, or picks one up from an earlier launch.
    public func start(_ state: State) {
        self.state = state
        keep?(state)
        report()
    }

    /// The phone is out of the party: nothing more is asked or sent.
    public func stop() {
        guard state != nil else { return }
        state = nil
        sending = nil
        keep?(nil)
        report()
    }

    /// Queues changes. They go out now if they can, and later if they cannot.
    public func send(saves: [PartyKey], deletes: [PartyKey]) {
        guard var current = state else { return }
        for key in saves {
            current.deletes.removeAll { $0 == key }
            if !current.saves.contains(key) { current.saves.append(key) }
            if sending == key { touched = true }
        }
        for key in deletes {
            current.saves.removeAll { $0 == key }
            if !current.deletes.contains(key) { current.deletes.append(key) }
        }
        state = current
        keep?(current)
        report()
        Task { await refresh() }
    }

    public func hasUnsent(_ key: PartyKey) -> Bool {
        state?.saves.contains(key) ?? false
    }

    public var pending: Int {
        (state?.saves.count ?? 0) + (state?.deletes.count ?? 0)
    }

    /// Asks and sends now. Returns when both are done, or cannot go on for now.
    public func refresh() async {
        if let running {
            again = true
            await running.value
            return
        }
        let task = Task { @MainActor [weak self] in
            repeat {
                self?.again = false
                await self?.round()
            } while self?.again == true && self?.state != nil
            self?.running = nil
        }
        running = task
        await task.value
    }

    // MARK: A round

    private struct Stopped: Error {}

    private func round() async {
        guard state != nil else { return }
        busy = true
        report()
        do {
            try await pull()
            try await push()
        } catch ServerError.signedOut {
            signedOut?()
        } catch {
            // No connection, a busy server, or the party was left meanwhile. What waits
            // stays in the queue for the next round.
        }
        busy = false
        report()
    }

    /// The party, while the phone is still in the one it was in when it asked.
    private func still(_ party: String) throws {
        guard state?.party == party else { throw Stopped() }
    }

    private func report() {
        delegate?.partyActivity(busy: busy, pending: pending)
    }

    private func ended() {
        guard state != nil else { return }
        stop()
        delegate?.partyEnded()
    }

    // MARK: Asking

    private func pull() async throws {
        while let current = state {
            guard let changes = try await backend.changes(in: current.party, since: current.since) else {
                // Closed by its founder, or this member was taken out.
                try still(current.party)
                ended()
                throw Stopped()
            }
            var items: [PartyItem] = []
            var deleted: [PartyKey] = []
            for row in changes.players {
                if row.deletedAt != nil { deleted.append(PartyKey(.player, row.id)) }
                else if let item = try await item(from: row, in: current.party) { items.append(item) }
            }
            for row in changes.memories {
                if row.deletedAt != nil { deleted.append(PartyKey(.memory, row.id)) }
                else if let item = try await item(from: row, in: current.party) { items.append(item) }
            }
            for row in changes.comments {
                if row.deletedAt != nil { deleted.append(PartyKey(.comment, row.id)) }
                else if let item = item(from: row) { items.append(item) }
            }
            try still(current.party)
            // Shared, taken back and shared again before the party's shell was heard of:
            // the shell is this phone's own doing, and what waits to go out fills it.
            deleted.removeAll { hasUnsent($0) && PartyMeta(delegate?.partyItem(for: $0)?.meta) == nil }
            if !items.isEmpty || !deleted.isEmpty { delegate?.partyReceived(items, deleted: deleted) }
            // A change that waited here and gave way to the party's version has nothing left to say.
            for item in items where hasUnsent(item.key) && delegate?.partyItem(for: item.key) == item {
                state?.saves.removeAll { $0 == item.key }
            }
            state?.since = changes.upto
            keep?(state)
            if changes.upto >= changes.seq { return }
        }
    }

    /// What the phone has of a row, and whether the party's version is news to it. A
    /// version it has already is its own change, coming back.
    private func known(_ key: PartyKey, seq: Int, always: Bool) -> (item: PartyItem?, isNews: Bool) {
        let item = delegate?.partyItem(for: key)
        return (item, always || PartyMeta(item?.meta)?.seq != seq)
    }

    private func item(from row: PartyServer.Player, in party: String, always: Bool = false) async throws -> PartyItem? {
        let (have, isNews) = known(PartyKey(.player, row.id), seq: row.seq, always: always)
        guard isNews else { return nil }
        let (photo, source) = try await photo(row.photo, in: party, have: have)
        return .player(.init(id: row.id, name: row.name, photo: photo, createdAt: row.createdAt, ownerID: row.profileID,
                             modifiedAt: row.modifiedAt, meta: PartyMeta(seq: row.seq, source: source, photo: row.photo).data))
    }

    private func item(from row: PartyServer.Memory, in party: String, always: Bool = false) async throws -> PartyItem? {
        let (have, isNews) = known(PartyKey(.memory, row.id), seq: row.seq, always: always)
        guard isNews else { return nil }
        let (photo, source) = try await photo(row.photo, in: party, have: have)
        return .memory(.init(id: row.id, date: row.date, winner: row.winner, players: row.players, title: row.title, note: row.note,
                             photo: photo, board: row.board?.data, createdAt: row.createdAt, authorID: row.authorID,
                             authorName: row.authorName, modifiedAt: row.modifiedAt,
                             meta: PartyMeta(seq: row.seq, source: source, photo: row.photo, thumb: row.thumb).data,
                             game: row.game, scores: row.scores?.data, playerIDs: row.playerIDs, winnerID: row.winnerID))
    }

    private func item(from row: PartyServer.Comment, always: Bool = false) -> PartyItem? {
        guard known(PartyKey(.comment, row.id), seq: row.seq, always: always).isNews else { return nil }
        return .comment(.init(id: row.id, memoryID: row.memoryID, authorID: row.authorID, authorName: row.authorName,
                              text: row.text, createdAt: row.createdAt, meta: PartyMeta(seq: row.seq).data))
    }

    /// The photo a row shows, and the mark of its bytes. It is fetched unless the phone
    /// holds that very file already. A file that is not there leaves the row without one.
    private func photo(_ name: String?, in party: String, have: PartyItem?) async throws -> (Data?, String?) {
        guard let name else { return (nil, nil) }
        if let held = have?.photo, let meta = PartyMeta(have?.meta), meta.photo == name, meta.source == PartyMeta.mark(of: held) {
            return (held, meta.source)
        }
        do {
            let data = try await backend.photo(name, in: party)
            return (data, PartyMeta.mark(of: data))
        } catch let error as ServerError where Self.isFinal(error) {
            return (nil, nil)
        }
    }

    /// The server said no, and would say no again.
    private static func isFinal(_ error: ServerError) -> Bool {
        if case .refused = error { return !error.isPassing }
        return false
    }

    // MARK: Sending

    private func push() async throws {
        var tries: [PartyKey: Int] = [:]
        while let current = state {
            guard let key = current.deletes.first ?? current.saves.first else { return }
            let deleting = current.deletes.first != nil
            tries[key, default: 0] += 1
            // Two phones that keep changing the same thing take turns, not this round forever.
            guard tries[key, default: 0] <= 4 else { return }

            var resend = false
            sending = deleting ? nil : key
            touched = false
            defer { sending = nil }
            do {
                if deleting {
                    try await delete(key, in: current.party)
                } else {
                    resend = try await save(key, in: current.party)
                }
            } catch let error as ServerError where Self.isFinal(error) {
                letGo?(key, error)
            }
            try still(current.party)
            if deleting {
                state?.deletes.removeAll { $0 == key }
            } else if !resend && !touched {
                state?.saves.removeAll { $0 == key }
            }
            sending = nil
            keep?(state)
            report()
        }
    }

    private struct Files: Equatable {
        var source: String?
        var photo: String?
        var thumb: String?

        var names: [String] { [photo, thumb].compactMap { $0 } }
    }

    /// True when it has to go again: another phone changed it first and this phone's
    /// version is the one that stays.
    private func save(_ key: PartyKey, in party: String) async throws -> Bool {
        // Gone or made private since it was queued: nothing to send.
        guard let item = delegate?.partyItem(for: key) else { return false }
        let meta = PartyMeta(item.meta)
        switch item {
        case .player(let player):
            let files = try await files(for: player.photo, meta, in: party) { [photos] in photos.face($0).map { [$0] } }
            let row = PartyServer.Player(partyID: party, id: player.id, profileID: player.ownerID, name: player.name, photo: files.photo,
                                         createdAt: player.createdAt, modifiedAt: player.modifiedAt ?? player.createdAt)
            return try await settle(key, row, was: meta, files: files, in: party)
        case .memory(let memory):
            let files = try await files(for: memory.photo, meta, in: party) { [photos] in photos.memory($0).map { [$0.full, $0.thumb] } }
            let row = PartyServer.Memory(partyID: party, id: memory.id, authorID: memory.authorID, authorName: memory.authorName ?? "",
                                         date: memory.date, winner: memory.winner, winnerID: memory.winnerID, players: memory.players,
                                         playerIDs: memory.playerIDs, title: memory.title, note: memory.note, photo: files.photo,
                                         thumb: files.thumb, board: memory.board.flatMap(JSONValue.init(data:)), game: memory.game,
                                         scores: memory.scores.flatMap(JSONValue.init(data:)), createdAt: memory.createdAt,
                                         modifiedAt: memory.modifiedAt ?? memory.createdAt)
            return try await settle(key, row, was: meta, files: files, in: party)
        case .comment(let comment):
            let row = PartyServer.Comment(partyID: party, id: comment.id, memoryID: comment.memoryID, authorID: comment.authorID,
                                          authorName: comment.authorName, text: comment.text, createdAt: comment.createdAt)
            return try await settle(key, row, was: meta, files: Files(), in: party)
        }
    }

    /// The party's files for the photo this phone holds. They are pressed and sent only
    /// when the photo is not the one the party has already.
    private func files(for photo: Data?, _ meta: PartyMeta?, in party: String,
                       pressed: @escaping @Sendable (Data) -> [PartyPhotos.File]?) async throws -> Files {
        guard let photo else { return Files() }
        let source = PartyMeta.mark(of: photo)
        if let meta, meta.source == source, meta.photo != nil {
            return Files(source: source, photo: meta.photo, thumb: meta.thumb)
        }
        // Pressing a photo takes a moment: not on the thread the screens are drawn on.
        guard let made = await Task.detached(priority: .utility, operation: { pressed(photo) }).value, let first = made.first else { return Files() }
        do {
            for file in made {
                try await backend.addPhoto(file.data, name: file.name, contentType: file.contentType, to: party)
            }
        } catch let error as ServerError where Self.isFinal(error) {
            // The storage will not have it. The row goes without its photo rather than not at all.
            return Files()
        }
        return Files(source: source, photo: first.name, thumb: made.count > 1 ? made[1].name : nil)
    }

    private func settle<Row: PartyRow>(_ key: PartyKey, _ row: Row, was meta: PartyMeta?, files: Files, in party: String) async throws -> Bool {
        var outcome = try await backend.store(row, over: meta?.seq)
        if meta == nil, case .stale(let shell?) = outcome, shell.deletedAt != nil {
            // Shared, taken back, and now shared again: the empty shell is filled anew.
            outcome = try await backend.store(row, over: shell.seq, reviving: true)
        }
        try still(party)
        switch outcome {
        case .stored(let stored):
            delegate?.partyStored(key, meta: PartyMeta(seq: stored.seq, source: files.source, photo: files.photo, thumb: files.thumb).data)
            // A photo that was replaced or taken off is no longer anyone's.
            await discard((meta.map { [$0.photo, $0.thumb].compactMap { $0 } } ?? []).filter { !files.names.contains($0) }, in: party)
            return false

        case .stale(let theirs?):
            if theirs.deletedAt != nil {
                delegate?.partyReceived([], deleted: [key])
                return false
            }
            // Another phone changed it first. The app decides which version stays.
            guard let item = try await item(from: theirs, in: party) else { return false }
            try still(party)
            return delegate?.partyConflict(with: item) ?? false

        case .stale(nil):
            return false

        case .refused(let theirs):
            // The party's rules do not let this member write it: the party's version stands.
            state?.saves.removeAll { $0 == key }
            touched = false
            if let theirs {
                if theirs.deletedAt != nil {
                    delegate?.partyReceived([], deleted: [key])
                } else if let item = try await item(from: theirs, in: party) {
                    try still(party)
                    delegate?.partyReceived([item], deleted: [])
                }
            }
            return false
        }
    }

    private func item<Row: PartyRow>(from row: Row, in party: String) async throws -> PartyItem? {
        if let player = row as? PartyServer.Player { return try await item(from: player, in: party, always: true) }
        if let memory = row as? PartyServer.Memory { return try await item(from: memory, in: party, always: true) }
        if let comment = row as? PartyServer.Comment { return item(from: comment, always: true) }
        return nil
    }

    private func delete(_ key: PartyKey, in party: String) async throws {
        switch key.kind {
        case .memory:
            // Its files are read off the row first: the shell that stays no longer names them.
            let before = try await backend.row(PartyServer.Memory.self, id: key.id, in: party)
            if try await backend.remove(PartyServer.Memory.self, id: key.id, in: party) != nil, let before {
                await discard([before.photo, before.thumb].compactMap { $0 }, in: party)
            }
        case .player:
            let before = try await backend.row(PartyServer.Player.self, id: key.id, in: party)
            if try await backend.remove(PartyServer.Player.self, id: key.id, in: party) != nil, let before {
                await discard([before.photo].compactMap { $0 }, in: party)
            }
        case .comment:
            _ = try await backend.remove(PartyServer.Comment.self, id: key.id, in: party)
        }
    }

    /// Removes files no row shows any more. Whatever goes wrong here costs storage, not
    /// a memory: the next sweep finds what is left.
    private func discard(_ names: [String], in party: String) async {
        guard !names.isEmpty, let shown = try? await backend.photosInUse(names, in: party) else { return }
        let loose = names.filter { !shown.contains($0) }
        if !loose.isEmpty { try? await backend.removePhotos(loose, in: party) }
    }
}
