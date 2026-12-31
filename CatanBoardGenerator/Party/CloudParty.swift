import Foundation
import CloudKit
import os
import BoardCore

/// A party kept in iCloud.
///
/// The party is one record zone in its founder's private database, shared with a link.
/// Its players, memories and comments are records in that zone; photos are assets. The
/// founder reaches the zone through their private database, everyone else through
/// their shared database. Nothing goes to a server of the app's own, and nothing is
/// readable by the developer.
///
/// `CKSyncEngine` does the fetching, the sending, the retrying and the waking on a
/// change from another phone. This class turns the app's items into records and back.
@MainActor
final class CloudParty: NSObject, PartyTransport, CKSyncEngineDelegate {
    static let containerID = "iCloud.com.semihtakilan.boardnight"

    weak var delegate: PartyTransportDelegate?

    private lazy var container = CKContainer(identifier: CloudParty.containerID)
    private var engine: CKSyncEngine?
    private var zoneID: CKRecordZone.ID?
    /// Fetches and sends under way.
    private var working = 0
    private let log = Logger(subsystem: "com.semihtakilan.boardnight", category: "party")

    /// Records are sent a few at a time: each may carry a photo.
    private static let batchSize = 20

    // MARK: PartyTransport

    func availability() async -> PartyAvailability {
        guard let status = try? await container.accountStatus() else { return .unknown }
        switch status {
        case .available: return .ready
        case .noAccount: return .noAccount
        case .restricted: return .restricted
        default: return .unknown
        }
    }

    func create(title: String) async throws -> PartyInfo {
        let me = try await container.userRecordID().recordName
        let zoneID = CKRecordZone.ID(zoneName: "party-" + UUID().uuidString, ownerName: CKCurrentUserDefaultName)
        let database = container.privateCloudDatabase
        _ = try await database.save(CKRecordZone(zoneID: zoneID))

        // One share for the whole zone. Whoever has the link can join, read and write:
        // the link is the invitation.
        let share = CKShare(recordZoneID: zoneID)
        share[CKShare.SystemFieldKey.title] = title
        share.publicPermission = .readWrite
        let saved: CKShare?
        do {
            let result = try await database.modifyRecords(saving: [share], deleting: [])
            saved = try result.saveResults[share.recordID]?.get() as? CKShare
        } catch {
            // No share, no party: the empty zone is not left behind in the account.
            _ = try? await database.deleteRecordZone(withID: zoneID)
            throw error
        }

        let info = PartyInfo(zoneName: zoneID.zoneName, zoneOwner: zoneID.ownerName, isOwner: true, me: me,
                             inviteURL: saved?.url ?? share.url, myPlayerID: nil)
        start(info, fresh: true)
        return info
    }

    func join(_ invitation: PartyInvitation) async throws -> PartyInfo {
        guard case .cloud(let metadata) = invitation else { throw PartyError.badInvitation }
        guard metadata.participantRole != .owner else { throw PartyError.ownParty }
        let me = try await container.userRecordID().recordName
        if metadata.participantStatus != .accepted {
            _ = try await container.accept(metadata)
        }
        let zoneID = metadata.share.recordID.zoneID
        let info = PartyInfo(zoneName: zoneID.zoneName, zoneOwner: zoneID.ownerName, isOwner: false, me: me,
                             inviteURL: metadata.share.url, myPlayerID: nil)
        start(info, fresh: true)
        // What the party holds so far, before the newcomer is asked who they are. Without
        // a connection this fails and the engine catches up later.
        try? await engine?.fetchChanges()
        return info
    }

    func resume(_ info: PartyInfo) {
        start(info, fresh: false)
    }

    func send(saves: [PartyKey], deletes: [PartyKey]) {
        guard let engine else { return }
        let changes: [CKSyncEngine.PendingRecordZoneChange] =
            saves.compactMap { recordID($0).map { .saveRecord($0) } } + deletes.compactMap { recordID($0).map { .deleteRecord($0) } }
        engine.state.add(pendingRecordZoneChanges: changes)
        report()
    }

    func hasUnsent(_ key: PartyKey) -> Bool {
        guard let engine, let id = recordID(key) else { return false }
        return engine.state.pendingRecordZoneChanges.contains(.saveRecord(id))
    }

    func refresh() async {
        guard let engine else { return }
        try? await engine.fetchChanges()
        try? await engine.sendChanges()
    }

    func leave(_ info: PartyInfo) async throws {
        let zoneID = CKRecordZone.ID(zoneName: info.zoneName, ownerName: info.zoneOwner)
        do {
            if info.isOwner {
                // The founder deletes the zone: the party is closed for everyone.
                _ = try await container.privateCloudDatabase.deleteRecordZone(withID: zoneID)
            } else {
                // A member deletes the share from their side: iCloud takes them out of
                // the party and leaves it running for the others.
                let share = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
                _ = try await container.sharedCloudDatabase.deleteRecord(withID: share)
            }
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone || error.code == .unknownItem {
            // Already gone.
        }
        stop()
    }

    // MARK: The engine

    private var stateURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("party-sync.json")
    }

    private func start(_ info: PartyInfo, fresh: Bool) {
        zoneID = CKRecordZone.ID(zoneName: info.zoneName, ownerName: info.zoneOwner)
        if fresh { try? FileManager.default.removeItem(at: stateURL) }
        let saved = (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let database = info.isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase
        engine = CKSyncEngine(CKSyncEngine.Configuration(database: database, stateSerialization: saved, delegate: self))
    }

    private func stop() {
        engine = nil
        zoneID = nil
        working = 0
        try? FileManager.default.removeItem(at: stateURL)
        try? FileManager.default.removeItem(at: uploads)
    }

    private func report() {
        delegate?.partyActivity(busy: working > 0, pending: engine?.state.pendingRecordZoneChanges.count ?? 0)
    }

    private func ended() {
        guard engine != nil else { return }
        stop()
        delegate?.partyEnded()
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // An engine that was stopped may still finish what it had begun.
        guard syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let update):
            if let data = try? JSONEncoder().encode(update.stateSerialization) {
                try? data.write(to: stateURL, options: .atomic)
            }

        case .accountChange(let change):
            // Another account, or none: the party belonged to the one before.
            switch change.changeType {
            case .signOut, .switchAccounts: ended()
            default: break
            }

        case .fetchedDatabaseChanges(let changes):
            if changes.deletions.contains(where: { $0.zoneID == zoneID }) { ended() }

        case .fetchedRecordZoneChanges(let changes):
            let items = changes.modifications.compactMap { item(from: $0.record) }
            let deleted = changes.deletions.compactMap { $0.recordID.zoneID == zoneID ? key($0.recordID) : nil }
            if !items.isEmpty || !deleted.isEmpty {
                delegate?.partyReceived(items, deleted: deleted)
            }

        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords {
                if let key = key(record.recordID) { delegate?.partyStored(key, meta: CloudParty.systemFields(of: record)) }
            }
            for failure in sent.failedRecordSaves {
                failed(failure.record, error: failure.error, engine: syncEngine)
            }

        case .willFetchChanges, .willSendChanges:
            working += 1

        case .didFetchChanges, .didSendChanges:
            working = max(0, working - 1)
            // Photos staged for sending are done with once nothing is under way.
            if working == 0 { try? FileManager.default.removeItem(at: uploads) }

        default:
            break
        }
        report()
    }

    /// A record the party did not take.
    private func failed(_ record: CKRecord, error: CKError, engine: CKSyncEngine) {
        guard let key = key(record.recordID) else { return }
        switch error.code {
        case .serverRecordChanged:
            // Another phone changed it first. The app decides which version stays.
            guard let theirs = error.serverRecord, let item = item(from: theirs) else { return }
            if delegate?.partyConflict(with: item) == true {
                engine.state.add(pendingRecordZoneChanges: [.saveRecord(record.recordID)])
            }
        case .unknownItem:
            // Deleted on another phone while it was being changed here.
            delegate?.partyReceived([], deleted: [key])
        case .zoneNotFound, .userDeletedZone:
            ended()
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited, .notAuthenticated, .operationCancelled:
            // The engine tries these again by itself.
            break
        default:
            log.error("Could not save \(record.recordID.recordName, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }.prefix(CloudParty.batchSize)
        var saves: [CKRecord] = []
        var deletes: [CKRecord.ID] = []
        var gone: [CKSyncEngine.PendingRecordZoneChange] = []
        for change in pending {
            switch change {
            case .saveRecord(let id):
                // Deleted or made private since it was queued: nothing to send.
                if let key = key(id), let item = delegate?.partyItem(for: key), let record = record(from: item) {
                    saves.append(record)
                } else {
                    gone.append(change)
                }
            case .deleteRecord(let id):
                deletes.append(id)
            @unknown default:
                gone.append(change)
            }
        }
        if !gone.isEmpty { syncEngine.state.remove(pendingRecordZoneChanges: gone) }
        guard !saves.isEmpty || !deletes.isEmpty else { return nil }
        return CKSyncEngine.RecordZoneChangeBatch(recordsToSave: saves, recordIDsToDelete: deletes, atomicByZone: false)
    }

    // MARK: Records

    private enum Field {
        static let date = "date", winner = "winner", players = "players", title = "title", note = "note"
        static let photo = "photo", board = "board", createdAt = "createdAt", modifiedAt = "modifiedAt"
        static let authorID = "authorID", authorName = "authorName"
        static let name = "name", ownerID = "ownerID"
        static let memory = "memory", text = "text"
        static let game = "game", scores = "scores"
    }

    private static func type(of kind: PartyKey.Kind) -> CKRecord.RecordType {
        switch kind {
        case .memory: return "Memory"
        case .player: return "Player"
        case .comment: return "Comment"
        }
    }

    /// A record is named after what it holds: "memory.<id>".
    private func recordID(_ key: PartyKey) -> CKRecord.ID? {
        zoneID.map { CKRecord.ID(recordName: key.kind.rawValue + "." + key.id, zoneID: $0) }
    }

    private func key(_ id: CKRecord.ID) -> PartyKey? {
        let parts = id.recordName.split(separator: ".", maxSplits: 1)
        guard parts.count == 2, let kind = PartyKey.Kind(rawValue: String(parts[0])) else { return nil }
        return PartyKey(kind, String(parts[1]))
    }

    private func record(from item: PartyItem) -> CKRecord? {
        guard let id = recordID(item.key) else { return nil }
        // A record the party already has is sent on top of what the party knows of it,
        // so the party can tell when another phone changed it in between.
        var record = CKRecord(recordType: CloudParty.type(of: item.key.kind), recordID: id)
        if let known = item.meta.flatMap(CloudParty.record(fromSystemFields:)), known.recordID == id {
            record = known
        }
        switch item {
        case .memory(let memory):
            record[Field.date] = memory.date
            record[Field.winner] = memory.winner
            record[Field.players] = (memory.players?.isEmpty ?? true) ? nil : memory.players
            record[Field.title] = memory.title
            record[Field.note] = memory.note
            record[Field.photo] = asset(memory.photo, for: id)
            record[Field.board] = memory.board
            record[Field.game] = memory.game
            record[Field.scores] = memory.scores
            record[Field.createdAt] = memory.createdAt
            record[Field.authorID] = memory.authorID
            record[Field.authorName] = memory.authorName
            record[Field.modifiedAt] = memory.modifiedAt
        case .player(let player):
            record[Field.name] = player.name
            record[Field.photo] = asset(player.photo, for: id)
            record[Field.createdAt] = player.createdAt
            record[Field.ownerID] = player.ownerID
            record[Field.modifiedAt] = player.modifiedAt
        case .comment(let comment):
            // Comments go when their memory goes.
            if let memory = recordID(PartyKey(.memory, comment.memoryID)) {
                record[Field.memory] = CKRecord.Reference(recordID: memory, action: .deleteSelf)
            }
            record[Field.authorID] = comment.authorID
            record[Field.authorName] = comment.authorName
            record[Field.text] = comment.text
            record[Field.createdAt] = comment.createdAt
        }
        return record
    }

    private func item(from record: CKRecord) -> PartyItem? {
        guard record.recordID.zoneID == zoneID, let key = key(record.recordID) else { return nil }
        let meta = CloudParty.systemFields(of: record)
        let created = record[Field.createdAt] as? Date ?? record.creationDate ?? Date()
        switch key.kind {
        case .memory:
            guard let date = record[Field.date] as? Date, let winner = record[Field.winner] as? String else { return nil }
            return .memory(.init(id: key.id, date: date, winner: winner, players: record[Field.players] as? [String],
                                 title: record[Field.title] as? String ?? "", note: record[Field.note] as? String ?? "",
                                 photo: data(record[Field.photo]), board: record[Field.board] as? Data, createdAt: created,
                                 authorID: record[Field.authorID] as? String, authorName: record[Field.authorName] as? String,
                                 modifiedAt: record[Field.modifiedAt] as? Date, meta: meta,
                                 game: record[Field.game] as? String, scores: record[Field.scores] as? Data))
        case .player:
            guard let name = record[Field.name] as? String else { return nil }
            return .player(.init(id: key.id, name: name, photo: data(record[Field.photo]), createdAt: created,
                                 ownerID: record[Field.ownerID] as? String, modifiedAt: record[Field.modifiedAt] as? Date, meta: meta))
        case .comment:
            guard let memory = (record[Field.memory] as? CKRecord.Reference).flatMap({ self.key($0.recordID) }),
                  let text = record[Field.text] as? String else { return nil }
            return .comment(.init(id: key.id, memoryID: memory.id, authorID: record[Field.authorID] as? String,
                                  authorName: record[Field.authorName] as? String ?? "", text: text, createdAt: created, meta: meta))
        }
    }

    // MARK: Photos

    /// Photos wait here as files while they are sent.
    private var uploads: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("party-uploads", isDirectory: true)
    }

    private func asset(_ photo: Data?, for id: CKRecord.ID) -> CKAsset? {
        guard let photo else { return nil }
        try? FileManager.default.createDirectory(at: uploads, withIntermediateDirectories: true)
        let file = uploads.appendingPathComponent(UUID().uuidString + ".jpg")
        do {
            try photo.write(to: file, options: .atomic)
            return CKAsset(fileURL: file)
        } catch {
            log.error("Could not stage the photo of \(id.recordName, privacy: .public)")
            return nil
        }
    }

    private func data(_ value: CKRecordValue?) -> Data? {
        (value as? CKAsset)?.fileURL.flatMap { try? Data(contentsOf: $0) }
    }

    // MARK: Bookkeeping

    /// What iCloud needs to know a record again: its id and its change tag, without its fields.
    private static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    private static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}
