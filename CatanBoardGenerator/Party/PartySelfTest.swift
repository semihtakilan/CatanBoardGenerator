#if DEBUG
import BoardCore
import CloudKit
import os
import SwiftData
import UIKit

/// A run against the real iCloud, for development builds only. It founds a party,
/// shares players, a memory with a photo and a comment, reads back what reached the
/// server, changes and deletes, and closes the party again. The stand-in party of the
/// UI tests cannot show whether iCloud accepts any of this; this can.
///
/// Started with `PARTY_SELFTEST` in the environment, on a device or Mac that is signed
/// in to iCloud. The result goes to the log (category "selftest") and is written to
/// Documents/party-selftest.txt; the app quits when `PARTY_SELFTEST` is `quit`.
@MainActor
enum PartySelfTest {
    static var wanted: Bool { ProcessInfo.processInfo.environment["PARTY_SELFTEST"] != nil }

    private static var lines: [String] = []
    private static var failures = 0

    private static let log = Logger(subsystem: "com.semihtakilan.boardnight", category: "selftest")

    private static func note(_ line: String) {
        lines.append(line)
        log.notice("\(line, privacy: .public)")
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("party-selftest.txt")
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    private static func check(_ what: String, _ passed: Bool, _ detail: String = "") {
        if !passed { failures += 1 }
        note((passed ? "ok    " : "FAIL  ") + what + (detail.isEmpty ? "" : "  [" + detail + "]"))
    }

    /// Waits until nothing is waiting to be sent and no fetch or send is under way.
    private static func settled(_ party: PartyStore, seconds: Double = 90) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        var quiet = 0
        while Date() < end {
            try? await Task.sleep(nanoseconds: 500_000_000)
            quiet = (party.pending == 0 && !party.busy) ? quiet + 1 : 0
            if quiet >= 4 { return true }
        }
        return false
    }

    private static func photo() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 180))
        return renderer.jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
            UIColor.white.setFill()
            context.fill(CGRect(x: 60, y: 50, width: 120, height: 80))
        }
    }

    static func run(party: PartyStore, context: ModelContext) async {
        note("Party self-test, \(Date().formatted(.iso8601))")
        let container = CKContainer(identifier: CloudParty.containerID)
        let database = container.privateCloudDatabase

        do {
            let status = try await container.accountStatus()
            check("iCloud account is available", status == .available, "status \(status.rawValue)")
            guard status == .available else { return finish() }
        } catch {
            check("iCloud account status", false, "\(error)")
            return finish()
        }
        if party.inParty {
            note("Already in a party: leaving it first.")
            _ = await party.leave()
        }

        // 1. Found a party with a roster of three.
        let names = ["North", "South", "East"]
        var roster: [Player] = []
        let known = (try? context.fetch(FetchDescriptor<Player>())) ?? []
        for name in names {
            if let player = known.first(where: { $0.name == name }) { roster.append(player); continue }
            let player = Player(name: name, photo: name == "North" ? photo() : nil)
            context.insert(player)
            roster.append(player)
        }
        try? context.save()
        let founded = await party.create(as: .player(roster[0]))
        check("Party founded", founded, party.notice?.message ?? "")
        guard founded, let info = party.info else {
            // The store hides the reason from the screen; ask iCloud directly for it.
            do { _ = try await database.save(CKRecordZone(zoneName: "selftest-probe")); note("A plain zone can be saved.")
                 _ = try? await database.deleteRecordZone(withID: CKRecordZone.ID(zoneName: "selftest-probe", ownerName: CKCurrentUserDefaultName)) }
            catch { note("Saving a plain zone fails with: \(error)") }
            return finish()
        }
        let zone = CKRecordZone.ID(zoneName: info.zoneName, ownerName: CKCurrentUserDefaultName)
        check("Founder is the owner", info.isOwner)
        check("Invitation link exists", info.inviteURL != nil, info.inviteURL?.host ?? "")
        check("Roster sent", await settled(party), "pending \(party.pending)")

        func server(_ kind: String, _ id: String) async -> CKRecord? {
            try? await database.record(for: CKRecord.ID(recordName: kind + "." + id, zoneID: zone))
        }
        for player in roster {
            let record = await server("player", player.stableID)
            check("Server has player \(player.name)", record?["name"] as? String == player.name)
            check("Player \(player.name) keeps its change tag", player.cloudMeta != nil)
        }
        let north = await server("player", roster[0].stableID)
        check("Founder's profile carries their id", north?["ownerID"] as? String == info.me)
        check("Player photo arrived as an asset", (north?["photo"] as? CKAsset)?.fileURL != nil)
        do {
            let share = try await database.record(for: CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zone)) as? CKShare
            check("Share is joined by link", share?.publicPermission == .readWrite, "permission \(share?.publicPermission.rawValue ?? -1)")
            check("Share has a link", share?.url != nil)
        } catch { check("Share can be read", false, "\(error)") }

        // 2. A memory with a photo, and a comment on it.
        // Every field is filled: iCloud's development schema learns its fields from what
        // is saved, and a field that was never saved would be missing in production.
        let island = IslandConfig(pack: .base, mode: .balanced, avoidClusters: true, shufflePorts: false, seed: 7)
        let memory = GameMemory(date: Date(), winner: "South", players: names, title: "Self-test night", note: "Written by the self-test.",
                                photo: photo(), board: island)
        let scores = Scoreboard(players: names, rounds: [[12, 30, 0], [41, 25, 17]])
        memory.game = Flip7.id
        memory.scores = scores
        context.insert(memory)
        try? context.save()
        party.saved(memory, share: true)
        party.comment("First comment", on: memory)
        check("Memory and comment sent", await settled(party), "pending \(party.pending)")
        var record = await server("memory", memory.stableID)
        check("Server has the memory", record?["title"] as? String == "Self-test night")
        check("Memory lists its table", (record?["players"] as? [String]) == names)
        check("Memory photo arrived as an asset", (record?["photo"] as? CKAsset)?.fileURL != nil)
        check("Memory names its author", record?["authorID"] as? String == info.me)
        check("Memory carries its board", (record?["board"] as? Data).flatMap { try? JSONDecoder().decode(IslandConfig.self, from: $0) } == island)
        check("Memory carries its game and scores", record?["game"] as? String == Flip7.id
              && (record?["scores"] as? Data).flatMap { try? JSONDecoder().decode(Scoreboard.self, from: $0) } == scores)
        let expected = ["authorID", "authorName", "board", "createdAt", "date", "game", "modifiedAt", "note", "photo", "players", "scores", "title", "winner"]
        check("Memory has every field", Set(record?.allKeys() ?? []) == Set(expected), (record?.allKeys() ?? []).sorted().joined(separator: ","))
        let comments = ((try? context.fetch(FetchDescriptor<MemoryComment>())) ?? []).filter { $0.memoryID == memory.stableID }
        check("Comment is stored on the phone", comments.count == 1)
        if let comment = comments.first {
            let sent = await server("comment", comment.uuid)
            check("Server has the comment", sent?["text"] as? String == "First comment")
            check("Comment points at its memory", (sent?["memory"] as? CKRecord.Reference)?.recordID.recordName == "memory." + memory.stableID)
        }

        // 3. A change to something already on the server: the change tag is put to use.
        memory.title = "Self-test night, edited"
        try? context.save()
        party.saved(memory, share: true)
        check("Edit sent", await settled(party), "pending \(party.pending)")
        record = await server("memory", memory.stableID)
        check("Server has the edited title", record?["title"] as? String == "Self-test night, edited")

        // 4. A second edit after a fetch, to see that nothing loops or conflicts.
        await party.refresh()
        memory.note = "Edited twice."
        try? context.save()
        party.saved(memory, share: true)
        check("Second edit sent", await settled(party), "pending \(party.pending)")
        record = await server("memory", memory.stableID)
        check("Server has the second edit", record?["note"] as? String == "Edited twice.")

        // 5. Deleting a comment, then taking the memory out of the party.
        if let comment = comments.first {
            let id = comment.uuid
            party.delete(comment)
            check("Comment delete sent", await settled(party))
            check("Server no longer has the comment", await server("comment", id) == nil)
        }
        party.comment("Goes with its memory", on: memory)
        _ = await settled(party)
        party.saved(memory, share: false)
        check("Unshare sent", await settled(party))
        check("Server no longer has the memory", await server("memory", memory.stableID) == nil)
        check("Memory stays on the phone, unshared", !memory.isShared && memory.cloudMeta == nil)

        // 6. Close the party.
        let closed = await party.leave()
        check("Party closed", closed, party.notice?.message ?? "")
        do {
            _ = try await database.recordZone(for: zone)
            check("Zone is gone from iCloud", false, "still there")
        } catch let error as CKError {
            check("Zone is gone from iCloud", error.code == .zoneNotFound || error.code == .userDeletedZone, "code \(error.code.rawValue)")
        } catch { check("Zone is gone from iCloud", false, "\(error)") }
        check("Not in a party any more", !party.inParty)
        check("Players stay on the phone as local players", roster.allSatisfy { !$0.isShared })

        // Leave the phone as it was found.
        context.delete(memory)
        for comment in ((try? context.fetch(FetchDescriptor<MemoryComment>())) ?? []) where comment.memoryID == memory.stableID { context.delete(comment) }
        for player in roster where !known.contains(where: { $0 === player }) { context.delete(player) }
        try? context.save()
        finish()
    }

    private static func finish() {
        note(failures == 0 ? "RESULT: passed" : "RESULT: \(failures) failed")
        if ProcessInfo.processInfo.environment["PARTY_SELFTEST"] == "quit" { exit(failures == 0 ? 0 : 1) }
    }
}
#endif
