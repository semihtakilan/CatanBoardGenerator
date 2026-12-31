import XCTest
@testable import BoardCore

/// A party as a server keeps it, in memory: the count, the shells, the versions, and
/// the rules of who may write what.
actor FakeTable {
    private var seq = 0
    private var rows: [String: any PartyRow] = [:]
    private(set) var files: [String: Data] = [:]
    private(set) var asked: [String] = []
    var page = 200
    var gone = false
    private var offline: Set<String> = []
    private var signedOut: Set<String> = []
    /// Ids the server finds wrong whoever sends them.
    var wrong: Set<String> = []
    private var beforeStore: (@Sendable () async -> Void)?

    func set(page: Int) { self.page = page }
    func set(gone: Bool) { self.gone = gone }
    func set(wrong: Set<String>) { self.wrong = wrong }
    func set(offline: Bool, for member: String) { if offline { self.offline.insert(member) } else { self.offline.remove(member) } }
    func set(signedOut: Bool, for member: String) { if signedOut { self.signedOut.insert(member) } else { self.signedOut.remove(member) } }
    func once(beforeStore: @escaping @Sendable () async -> Void) { self.beforeStore = beforeStore }
    func count(_ what: String) -> Int { asked.filter { $0.hasPrefix(what) }.count }
    func row<Row: PartyRow>(_ type: Row.Type, _ id: String) -> Row? { rows[Row.table + "/" + id] as? Row }
    func lose(file name: String) { files[name] = nil }

    private func reach(_ member: String, _ what: String) throws {
        asked.append(what)
        if signedOut.contains(member) { throw ServerError.signedOut }
        if offline.contains(member) { throw ServerError.offline }
    }

    private func mayWrite(_ row: any PartyRow, _ member: String) -> Bool {
        if let player = row as? PartyServer.Player { return player.profileID == nil || player.profileID == member }
        if let memory = row as? PartyServer.Memory { return memory.authorID == nil || memory.authorID == member }
        if let comment = row as? PartyServer.Comment { return comment.authorID == nil || comment.authorID == member }
        return false
    }

    func changes(since: Int, by member: String) throws -> PartyServer.Changes? {
        try reach(member, "changes")
        if gone { return nil }
        let upto = min(seq, since + page)
        func some<Row: PartyRow>(_ type: Row.Type) -> [Row] {
            rows.values.compactMap { $0 as? Row }.filter { $0.seq > since && $0.seq <= upto }.sorted { $0.seq < $1.seq }
        }
        return .init(seq: seq, upto: upto, players: some(PartyServer.Player.self), memories: some(PartyServer.Memory.self),
                     comments: some(PartyServer.Comment.self))
    }

    func read<Row: PartyRow>(_ type: Row.Type, _ id: String, by member: String) throws -> Row? {
        try reach(member, "row " + id)
        return rows[Row.table + "/" + id] as? Row
    }

    func store<Row: PartyRow>(_ row: Row, over known: Int?, reviving: Bool, by member: String) async throws -> PartyServer.Stored<Row> {
        try reach(member, "store " + row.id)
        if let hook = beforeStore {
            beforeStore = nil
            await hook()
        }
        if wrong.contains(row.id) { throw ServerError.refused(status: 400, code: "23514", message: "violates check constraint") }
        let place = Row.table + "/" + row.id
        let existing = rows[place] as? Row
        if let known {
            guard let existing, existing.seq == known else { return .stale(existing) }
            guard mayWrite(existing, member), mayWrite(row, member) else { return .refused(existing) }
        } else {
            if let existing { return .stale(existing) }
            guard mayWrite(row, member) else { return .refused(nil) }
        }
        var stored = row
        seq += 1
        stored.seq = seq
        stored.deletedAt = reviving ? nil : existing?.deletedAt
        rows[place] = stored
        return .stored(stored)
    }

    func remove<Row: PartyRow>(_ type: Row.Type, _ id: String, by member: String) throws -> Row? {
        try reach(member, "remove " + id)
        let place = Row.table + "/" + id
        guard var row = rows[place] as? Row, row.deletedAt == nil, mayWrite(row, member) else { return nil }
        if var memory = row as? PartyServer.Memory {
            memory.title = ""
            memory.photo = nil
            memory.thumb = nil
            row = memory as! Row
            // Its comments go with it.
            for case let comment as PartyServer.Comment in rows.values where comment.memoryID == id && comment.deletedAt == nil {
                var shell = comment
                seq += 1
                shell.seq = seq
                shell.text = ""
                shell.deletedAt = Date()
                rows[PartyServer.Comment.table + "/" + comment.id] = shell
            }
        }
        if var player = row as? PartyServer.Player {
            player.name = ""
            player.photo = nil
            row = player as! Row
        }
        seq += 1
        row.seq = seq
        row.deletedAt = Date()
        rows[place] = row
        return row
    }

    func add(file name: String, _ data: Data, by member: String) throws {
        try reach(member, "addPhoto " + name)
        if name.hasPrefix("refused") { throw ServerError.refused(status: 413, code: "Payload too large", message: "") }
        if files[name] == nil { files[name] = data }
    }

    func file(_ name: String, by member: String) throws -> Data {
        try reach(member, "photo " + name)
        guard let data = files[name] else { throw ServerError.refused(status: 404, code: "not_found", message: "Object not found") }
        return data
    }

    func remove(files names: [String], by member: String) throws {
        try reach(member, "removePhotos " + names.sorted().joined(separator: ","))
        for name in names { files[name] = nil }
    }

    func shown(_ names: [String], by member: String) throws -> Set<String> {
        try reach(member, "photosInUse")
        var shown: Set<String> = []
        for row in rows.values {
            if let memory = row as? PartyServer.Memory { shown.formUnion([memory.photo, memory.thumb].compactMap { $0 }) }
            if let player = row as? PartyServer.Player, let photo = player.photo { shown.insert(photo) }
        }
        return shown.intersection(names)
    }
}

/// One member's way to the party.
struct FakeBackend: PartyBackend {
    let table: FakeTable
    let me: String

    func changes(in party: String, since: Int) async throws -> PartyServer.Changes? { try await table.changes(since: since, by: me) }
    func row<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row? { try await table.read(type, id, by: me) }
    func store<Row: PartyRow>(_ row: Row, over seq: Int?, reviving: Bool) async throws -> PartyServer.Stored<Row> {
        try await table.store(row, over: seq, reviving: reviving, by: me)
    }
    func remove<Row: PartyRow>(_ type: Row.Type, id: String, in party: String) async throws -> Row? { try await table.remove(type, id, by: me) }
    func addPhoto(_ data: Data, name: String, contentType: String, to party: String) async throws { try await table.add(file: name, data, by: me) }
    func photo(_ name: String, in party: String) async throws -> Data { try await table.file(name, by: me) }
    func removePhotos(_ names: [String], in party: String) async throws { try await table.remove(files: names, by: me) }
    func photosInUse(_ names: [String], in party: String) async throws -> Set<String> { try await table.shown(names, by: me) }
}

/// A phone in the party: what it holds, and what the app does with the party's news.
@MainActor
final class FakePhone: PartyTransportDelegate {
    let me: String
    let sync: PartySync
    var items: [PartyKey: PartyItem] = [:]
    var received: [PartyKey] = []
    var removed: [PartyKey] = []
    var ended = false
    var kept: PartySync.State?
    var keptNothing = false
    var letGo: [PartyKey] = []
    var signedOut = 0
    var busiest = 0

    /// A photo "pressed" so the tests can tell what became of it: the whole picture is
    /// the bytes with a 1 after them, the small one with a 2, a face with a 3.
    static let photos = PartyPhotos(
        memory: { data in
            guard !data.isEmpty else { return nil }
            let refused = data.first == 0xEE ? "refused-" : ""
            return (.init(data: data + [1], name: refused + PartyMeta.mark(of: data + [1]) + ".heic", contentType: "image/heic"),
                    .init(data: data + [2], name: refused + PartyMeta.mark(of: data + [2]) + ".heic", contentType: "image/heic"))
        },
        face: { data in
            data.isEmpty ? nil : .init(data: data + [3], name: PartyMeta.mark(of: data + [3]) + ".heic", contentType: "image/heic")
        })

    convenience init(_ me: String, _ table: FakeTable, resuming state: PartySync.State? = nil) {
        self.init(me, backend: FakeBackend(table: table, me: me), photos: FakePhone.photos, state: state ?? .init(party: "party-1"))
    }

    init(_ me: String, backend: PartyBackend, photos: PartyPhotos, state: PartySync.State) {
        self.me = me
        sync = PartySync(backend: backend, photos: photos)
        sync.delegate = self
        sync.keep = { [weak self] state in
            self?.kept = state
            self?.keptNothing = state == nil
        }
        sync.letGo = { [weak self] key, _ in self?.letGo.append(key) }
        sync.signedOut = { [weak self] in self?.signedOut += 1 }
        sync.start(state)
    }

    /// A change made on this phone, as the app would make it.
    func change(_ item: PartyItem) {
        var item = item
        let meta = items[item.key]?.meta
        switch item {
        case .memory(var memory): memory.meta = meta; item = .memory(memory)
        case .player(var player): player.meta = meta; item = .player(player)
        case .comment(var comment): comment.meta = meta; item = .comment(comment)
        }
        items[item.key] = item
        sync.send(saves: [item.key], deletes: [])
    }

    func delete(_ key: PartyKey) {
        items[key] = nil
        sync.send(saves: [], deletes: [key])
    }

    private func changed(_ item: PartyItem?) -> Date? {
        switch item {
        case .memory(let memory)?: return memory.modifiedAt
        case .player(let player)?: return player.modifiedAt
        default: return nil
        }
    }

    private func with(meta: Data?, _ item: PartyItem) -> PartyItem {
        switch item {
        case .memory(var memory): memory.meta = meta; return .memory(memory)
        case .player(var player): player.meta = meta; return .player(player)
        case .comment(var comment): comment.meta = meta; return .comment(comment)
        }
    }

    func partyItem(for key: PartyKey) -> PartyItem? { items[key] }

    func partyReceived(_ items: [PartyItem], deleted: [PartyKey]) {
        for item in items {
            received.append(item.key)
            if let mine = self.items[item.key], sync.hasUnsent(item.key),
               PartyRules.localWins(localChanged: changed(mine), partyChanged: changed(item)) {
                self.items[item.key] = with(meta: item.meta, mine)
            } else {
                self.items[item.key] = item
            }
        }
        for key in deleted {
            removed.append(key)
            self.items[key] = nil
        }
    }

    func partyStored(_ key: PartyKey, meta: Data?) {
        if let item = items[key] { items[key] = with(meta: meta, item) }
    }

    func partyConflict(with item: PartyItem) -> Bool {
        if PartyRules.localWins(localChanged: changed(items[item.key]), partyChanged: changed(item)) {
            partyStored(item.key, meta: item.meta)
            return true
        }
        partyReceived([item], deleted: [])
        return false
    }

    func partyEnded() { ended = true }

    func partyActivity(busy: Bool, pending: Int) { busiest = max(busiest, pending) }

    func memory(_ id: String) -> PartyItem.Memory? {
        if case .memory(let memory)? = items[PartyKey(.memory, id)] { return memory }
        return nil
    }

    func player(_ id: String) -> PartyItem.Player? {
        if case .player(let player)? = items[PartyKey(.player, id)] { return player }
        return nil
    }
}

@MainActor
final class PartySyncTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private let picture = Data([7, 7, 7])

    private func memory(_ id: String = "memory-1", by author: String = "ada", title: String = "A long night", photo: Data? = nil,
                        changed: TimeInterval = 0) -> PartyItem {
        .memory(.init(id: id, date: day, winner: "Ada", players: ["Ada", "Guest"], title: title, photo: photo,
                      board: Data("{\"seed\":4}".utf8), createdAt: day, authorID: author, authorName: "Ada",
                      modifiedAt: day.addingTimeInterval(changed), game: "flip7", scores: Data("{\"rounds\":[[10,7]]}".utf8),
                      playerIDs: ["player-ada", "player-guest"], winnerID: "player-ada"))
    }

    private func guest(name: String = "Guest", photo: Data? = nil, changed: TimeInterval = 0) -> PartyItem {
        .player(.init(id: "player-guest", name: name, photo: photo, createdAt: day, modifiedAt: day.addingTimeInterval(changed)))
    }

    private func comment(_ id: String = "comment-1", by author: String = "bora") -> PartyItem {
        .comment(.init(id: id, memoryID: "memory-1", authorID: author, authorName: "Bora", text: "Well played", createdAt: day))
    }

    private func full(_ photo: Data) -> String { PartyMeta.mark(of: photo + [1]) + ".heic" }
    private func thumb(_ photo: Data) -> String { PartyMeta.mark(of: photo + [2]) + ".heic" }

    // MARK: From one phone to another

    func testAMemoryAndItsPhotoReachTheOtherPhone() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(memory(photo: picture))
        await ada.sync.refresh()

        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertEqual(row?.photo, full(picture))
        XCTAssertEqual(row?.thumb, thumb(picture))
        XCTAssertEqual(row?.scores, .object(["rounds": .array([.array([.number(10), .number(7)])])]))
        let files = await table.files
        XCTAssertEqual(files.keys.sorted(), [full(picture), thumb(picture)].sorted(), "The whole picture and the small one")
        XCTAssertEqual(PartyMeta(ada.memory("memory-1")?.meta), PartyMeta(seq: 1, source: PartyMeta.mark(of: picture), photo: full(picture), thumb: thumb(picture)))
        XCTAssertEqual(ada.sync.pending, 0)

        await bora.sync.refresh()
        let taken = try XCTUnwrap(bora.memory("memory-1"))
        XCTAssertEqual(taken.title, "A long night")
        XCTAssertEqual(taken.photo, picture + [1], "The other phone holds the whole picture as the party keeps it")
        XCTAssertEqual(taken.playerIDs, ["player-ada", "player-guest"])
        XCTAssertEqual(taken.winnerID, "player-ada")
        XCTAssertEqual(taken.board, Data("{\"seed\":4}".utf8))
        XCTAssertEqual(taken.authorID, "ada")
        XCTAssertEqual(bora.kept?.since, 1)
    }

    func testAPhonesOwnChangeIsNotTakenInAgain() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        ada.change(memory(photo: picture))
        await ada.sync.refresh()
        await ada.sync.refresh()
        XCTAssertEqual(ada.received, [], "What it sent is not news to it")
        XCTAssertEqual(ada.memory("memory-1")?.photo, picture, "Its own photo stays as it took it")
        let fetched = await table.count("photo ")
        XCTAssertEqual(fetched, 0, "It does not fetch the photo it sent")
        XCTAssertEqual(ada.kept?.since, 1)
    }

    func testAChangeOfWordsSendsNoPhotoAgain() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(memory(photo: picture))
        await ada.sync.refresh()
        await bora.sync.refresh()
        ada.change(memory(title: "A longer night", photo: picture, changed: 60))
        await ada.sync.refresh()
        await bora.sync.refresh()

        let sent = await table.count("addPhoto"), fetched = await table.count("photo ")
        XCTAssertEqual(sent, 2, "Pressed and sent once")
        XCTAssertEqual(fetched, 1, "Fetched once by the phone that did not have it")
        XCTAssertEqual(bora.memory("memory-1")?.title, "A longer night")
        XCTAssertEqual(bora.memory("memory-1")?.photo, picture + [1])
    }

    func testAPhotoThatWasFetchedIsNotPressedAgainWhenItsRowChanges() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(guest(photo: picture))
        await ada.sync.refresh()
        await bora.sync.refresh()
        // Any member may rename a guest. The face is the file the party already has.
        var renamed = try XCTUnwrap(bora.player("player-guest"))
        renamed.name = "Cem"
        renamed.modifiedAt = day.addingTimeInterval(60)
        bora.change(.player(renamed))
        await bora.sync.refresh()

        let sent = await table.count("addPhoto")
        XCTAssertEqual(sent, 1)
        let row = await table.row(PartyServer.Player.self, "player-guest")
        XCTAssertEqual(row?.name, "Cem")
        XCTAssertEqual(row?.photo, PartyMeta.mark(of: picture + [3]) + ".heic")
        let files = await table.files
        XCTAssertEqual(files.count, 1, "The face is still there")
    }

    func testAReplacedPhotoLeavesNoFilesBehind() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        let other = Data([9, 9])
        ada.change(memory(photo: picture))
        await ada.sync.refresh()
        ada.change(memory(photo: other, changed: 60))
        await ada.sync.refresh()
        var files = await table.files
        XCTAssertEqual(files.keys.sorted(), [full(other), thumb(other)].sorted())

        ada.change(memory(photo: nil, changed: 120))
        await ada.sync.refresh()
        files = await table.files
        XCTAssertEqual(files.count, 0, "A photo taken off a memory is taken off the storage")
        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertNil(row?.photo)
        XCTAssertNil(row?.thumb)
    }

    func testAFileTwoMemoriesShowStaysWhileOneOfThemDoes() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        ada.change(memory("memory-1", photo: picture))
        ada.change(memory("memory-2", photo: picture))
        await ada.sync.refresh()
        var files = await table.files
        XCTAssertEqual(files.count, 2, "The same picture is kept once")

        ada.delete(PartyKey(.memory, "memory-1"))
        await ada.sync.refresh()
        files = await table.files
        XCTAssertEqual(files.count, 2, "The other memory still shows it")

        ada.delete(PartyKey(.memory, "memory-2"))
        await ada.sync.refresh()
        files = await table.files
        XCTAssertEqual(files.count, 0)
    }

    func testWhatIsNoPictureGoesWithoutOne() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        ada.change(memory(photo: Data()))
        await ada.sync.refresh()
        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertEqual(row?.title, "A long night")
        XCTAssertNil(row?.photo)
    }

    func testAPhotoTheStorageRefusesDoesNotHoldItsMemoryBack() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        ada.change(memory(photo: Data([0xEE, 1])))
        await ada.sync.refresh()
        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertEqual(row?.title, "A long night")
        XCTAssertNil(row?.photo)
        XCTAssertEqual(ada.sync.pending, 0)
    }

    func testAMemoryWhoseFileIsMissingArrivesWithoutIt() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(memory(photo: picture))
        await ada.sync.refresh()
        await table.lose(file: full(picture))
        await bora.sync.refresh()
        XCTAssertEqual(bora.memory("memory-1")?.title, "A long night")
        XCTAssertNil(bora.memory("memory-1")?.photo)
        XCTAssertEqual(bora.kept?.since, 1)
    }

    // MARK: Without a connection

    func testChangesWaitForAConnectionAndOutlastTheApp() async throws {
        let table = FakeTable()
        await table.set(offline: true, for: "ada")
        let ada = FakePhone("ada", table)
        ada.change(memory(photo: picture))
        ada.change(comment(by: "ada"))
        await ada.sync.refresh()
        XCTAssertEqual(ada.sync.pending, 2)
        XCTAssertTrue(ada.sync.hasUnsent(PartyKey(.memory, "memory-1")))
        XCTAssertEqual(ada.kept?.saves, [PartyKey(.memory, "memory-1"), PartyKey(.comment, "comment-1")])

        // The app is closed and opened again: the queue is what was kept.
        let kept = try XCTUnwrap(ada.kept)
        let again = FakePhone("ada", table, resuming: try JSONDecoder().decode(PartySync.State.self, from: JSONEncoder().encode(kept)))
        again.items = ada.items
        await table.set(offline: false, for: "ada")
        await again.sync.refresh()
        XCTAssertEqual(again.sync.pending, 0)
        let row = await table.row(PartyServer.Comment.self, "comment-1")
        XCTAssertEqual(row?.text, "Well played")
        XCTAssertEqual(again.kept?.saves, [])
    }

    func testNothingOvertakesAChangeThatCouldNotGo() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        await table.set(offline: true, for: "ada")
        ada.change(memory())
        ada.change(comment(by: "ada"))
        await ada.sync.refresh()
        let tried = await table.count("store comment-1")
        XCTAssertEqual(tried, 0, "A comment does not go before the memory it is under")
    }

    func testAPhoneTheServerNoLongerKnowsKeepsItsChanges() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        await table.set(signedOut: true, for: "ada")
        ada.change(memory())
        await ada.sync.refresh()
        XCTAssertGreaterThan(ada.signedOut, 0)
        XCTAssertEqual(ada.sync.pending, 1)
        XCTAssertFalse(ada.ended)

        await table.set(signedOut: false, for: "ada")
        await ada.sync.refresh()
        XCTAssertEqual(ada.sync.pending, 0)
    }

    // MARK: Two phones, one thing

    func testTheLaterOfTwoChangesStaysOnBothPhones() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(guest())
        await ada.sync.refresh()
        await bora.sync.refresh()

        // Both rename the guest before either hears of the other.
        await table.set(offline: true, for: "bora")
        ada.change(guest(name: "Cem", changed: 60))
        await ada.sync.refresh()
        bora.change(guest(name: "Cemal", changed: 120))
        await bora.sync.refresh()
        await table.set(offline: false, for: "bora")
        await bora.sync.refresh()
        await ada.sync.refresh()

        XCTAssertEqual(bora.player("player-guest")?.name, "Cemal")
        XCTAssertEqual(ada.player("player-guest")?.name, "Cemal")
        let row = await table.row(PartyServer.Player.self, "player-guest")
        XCTAssertEqual(row?.name, "Cemal")
        XCTAssertEqual(bora.sync.pending, 0)
    }

    func testTheEarlierOfTwoChangesGivesWay() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(guest())
        await ada.sync.refresh()
        await bora.sync.refresh()

        await table.set(offline: true, for: "bora")
        bora.change(guest(name: "Cemal", changed: 60))
        await bora.sync.refresh()
        ada.change(guest(name: "Cem", changed: 120))
        await ada.sync.refresh()
        await table.set(offline: false, for: "bora")
        await bora.sync.refresh()

        XCTAssertEqual(bora.player("player-guest")?.name, "Cem")
        XCTAssertEqual(bora.sync.pending, 0)
        let stored = await table.count("store player-guest")
        XCTAssertEqual(stored, 2, "The older change is not sent at all once the newer one has been heard")
    }

    func testAChangeTheRulesRefuseGivesWayToThePartysVersion() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(memory())
        await ada.sync.refresh()
        await bora.sync.refresh()

        // The app would not offer this; a phone that tries anyway is put right.
        bora.change(memory(title: "Hacked", changed: 600))
        await bora.sync.refresh()
        XCTAssertEqual(bora.memory("memory-1")?.title, "A long night")
        XCTAssertEqual(bora.sync.pending, 0)
        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertEqual(row?.title, "A long night")
    }

    func testAChangeMadeWhileTheLastOneIsOnItsWayGoesOutToo() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        ada.change(memory())
        await ada.sync.refresh()

        let later = memory(title: "Second thoughts", changed: 120)
        await table.once { await MainActor.run { ada.change(later) } }
        ada.change(memory(title: "First thoughts", changed: 60))
        await ada.sync.refresh()

        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertEqual(row?.title, "Second thoughts")
        XCTAssertEqual(ada.sync.pending, 0)
    }

    func testAChangeTheServerFindsWrongIsLetGoAndTheRestGoesOn() async throws {
        let table = FakeTable()
        await table.set(wrong: ["memory-1"])
        let ada = FakePhone("ada", table)
        ada.change(memory("memory-1"))
        ada.change(memory("memory-2"))
        await ada.sync.refresh()
        XCTAssertEqual(ada.letGo, [PartyKey(.memory, "memory-1")])
        XCTAssertEqual(ada.sync.pending, 0)
        let row = await table.row(PartyServer.Memory.self, "memory-2")
        XCTAssertNotNil(row)
    }

    // MARK: Removing

    func testARemovedMemoryGoesFromTheOtherPhoneWithItsCommentsAndFiles() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(memory(photo: picture))
        await ada.sync.refresh()
        await bora.sync.refresh()
        bora.change(comment())
        await bora.sync.refresh()
        await ada.sync.refresh()
        XCTAssertNotNil(ada.items[PartyKey(.comment, "comment-1")])

        ada.delete(PartyKey(.memory, "memory-1"))
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertNil(bora.memory("memory-1"))
        XCTAssertNil(bora.items[PartyKey(.comment, "comment-1")])
        XCTAssertTrue(bora.removed.contains(PartyKey(.memory, "memory-1")))
        let files = await table.files
        XCTAssertEqual(files.count, 0)
    }

    func testAMemoryTakenBackAndSharedAgainComesBack() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(memory())
        await ada.sync.refresh()
        await bora.sync.refresh()

        // "Share with the party" switched off: the party's copy goes, the phone keeps its own.
        let own = try XCTUnwrap(ada.memory("memory-1"))
        ada.sync.send(saves: [], deletes: [PartyKey(.memory, "memory-1")])
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertNil(bora.memory("memory-1"))

        // Switched on again: the phone knows nothing of the shell the party kept.
        var fresh = own
        fresh.meta = nil
        fresh.title = "Shared again"
        ada.items[PartyKey(.memory, "memory-1")] = .memory(fresh)
        ada.sync.send(saves: [PartyKey(.memory, "memory-1")], deletes: [])
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertEqual(bora.memory("memory-1")?.title, "Shared again")
        XCTAssertNotNil(ada.memory("memory-1"), "The phone that shared it keeps it")
        let row = await table.row(PartyServer.Memory.self, "memory-1")
        XCTAssertNil(row?.deletedAt)
    }

    func testAChangeToWhatAnotherPhoneRemovedIsDropped() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        ada.change(guest())
        await ada.sync.refresh()
        await bora.sync.refresh()

        await table.set(offline: true, for: "bora")
        bora.change(guest(name: "Cem", changed: 60))
        await bora.sync.refresh()
        ada.delete(PartyKey(.player, "player-guest"))
        await ada.sync.refresh()
        await table.set(offline: false, for: "bora")
        await bora.sync.refresh()

        XCTAssertNil(bora.player("player-guest"))
        XCTAssertEqual(bora.sync.pending, 0)
        let row = await table.row(PartyServer.Player.self, "player-guest")
        XCTAssertNotNil(row?.deletedAt)
    }

    func testAQueuedChangeAndItsRemovalDoNotBothGo() async throws {
        let table = FakeTable()
        await table.set(offline: true, for: "ada")
        let ada = FakePhone("ada", table)
        ada.change(memory())
        ada.delete(PartyKey(.memory, "memory-1"))
        XCTAssertEqual(ada.kept?.saves, [])
        XCTAssertEqual(ada.kept?.deletes, [PartyKey(.memory, "memory-1")])
        ada.change(memory())
        XCTAssertEqual(ada.kept?.saves, [PartyKey(.memory, "memory-1")])
        XCTAssertEqual(ada.kept?.deletes, [])
    }

    // MARK: The run of changes

    func testALongRunOfChangesIsReadToItsEnd() async throws {
        let table = FakeTable()
        await table.set(page: 7)
        let ada = FakePhone("ada", table), bora = FakePhone("bora", table)
        for number in 1...30 { ada.change(memory("memory-\(number)")) }
        await ada.sync.refresh()
        await bora.sync.refresh()
        XCTAssertEqual(bora.items.count, 30)
        XCTAssertEqual(bora.kept?.since, 30)
        let asked = await table.count("changes")
        XCTAssertGreaterThanOrEqual(asked, 5)
    }

    func testAPartyThatIsGoneEndsOnThePhone() async throws {
        let table = FakeTable()
        let ada = FakePhone("ada", table)
        ada.change(memory())
        await ada.sync.refresh()
        await table.set(gone: true)
        await ada.sync.refresh()
        XCTAssertTrue(ada.ended)
        XCTAssertTrue(ada.keptNothing)
        XCTAssertNil(ada.sync.state)
        XCTAssertNotNil(ada.memory("memory-1"), "What the party shared stays on the phone")

        // Nothing more is asked once it is over.
        let before = await table.count("changes")
        ada.change(memory(title: "Too late", changed: 60))
        await ada.sync.refresh()
        let after = await table.count("changes")
        XCTAssertEqual(before, after)
    }

    func testThePhonesNotesOutlastTheApp() throws {
        let meta = PartyMeta(seq: 12, source: "a1", photo: "3f.heic", thumb: "9c.heic")
        XCTAssertEqual(PartyMeta(meta.data), meta)
        XCTAssertNil(PartyMeta(nil))
        XCTAssertNil(PartyMeta(Data("bplist00".utf8)), "The notes an iCloud party kept say nothing here")
        XCTAssertEqual(PartyMeta.mark(of: Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223")
    }
}
