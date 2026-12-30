import Foundation
import SwiftData
import BoardCore

/// Someone in the group, with a face. The roster grows on the players tab and from a
/// memory's "Who played?" list. Memories know players by name, so a name is unique on
/// the roster and renaming a player renames them in every memory (see `rename`).
@Model
final class Player {
    var name: String
    var createdAt: Date
    /// A small square-ish JPEG; nil shows the name's first letter.
    @Attribute(.externalStorage) var photo: Data?

    // What a party needs. All of it is optional: players from before parties open as they were.

    /// A lasting id, the same on every phone of the party. Given when first needed.
    var uuid: String?
    /// In the party: everyone in it sees this player. Nil counts as no.
    var shared: Bool?
    /// The party member whose profile this is, by their iCloud user id. Nil for a guest.
    var ownerID: String?
    var modifiedAt: Date?
    /// The party server's own bookkeeping for this record.
    var cloudMeta: Data?

    init(name: String, createdAt: Date = Date(), photo: Data? = nil) {
        self.name = name
        self.createdAt = createdAt
        self.photo = photo
        self.uuid = UUID().uuidString
    }

    /// The roster stays small enough to pick from at a glance.
    static let rosterLimit = 20
    static let nameLimit = 16

    var isShared: Bool { shared ?? false }

    /// The lasting id, made on the spot for a player from before parties.
    var stableID: String {
        if let uuid { return uuid }
        let made = UUID().uuidString
        uuid = made
        return made
    }

    var entry: PartyRules.Entry {
        PartyRules.Entry(id: stableID, name: name, owner: ownerID, createdAt: createdAt, shared: isShared)
    }

    /// A typed name made fit for the roster: single spaces, a capital first letter by the
    /// rules of the app's language (in Turkish ı → I and i → İ), no longer than `nameLimit`.
    static func tidy(_ typed: String) -> String {
        let joined = typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = String(joined.prefix(nameLimit)).trimmingCharacters(in: .whitespaces)
        return name.prefix(1).uppercased(with: .current) + name.dropFirst()
    }

    /// Whether two names are the same player, whatever their capitals.
    static func same(_ a: String, _ b: String) -> Bool {
        PartyRules.sameName(a, b)
    }

    /// Gives the player a new name, in every memory too. Returns the memories it changed.
    @discardableResult
    func rename(to newName: String, in memories: [GameMemory]) -> [GameMemory] {
        let old = name
        guard old != newName else { return [] }
        var changed: [GameMemory] = []
        for memory in memories {
            var touched = false
            if memory.winner == old {
                memory.winner = newName
                touched = true
            }
            if let players = memory.players, players.contains(old) {
                memory.players = players.map { $0 == old ? newName : $0 }
                touched = true
            }
            if var scores = memory.scores, scores.players.contains(old) {
                scores.rename(old, to: newName)
                memory.scores = scores
                touched = true
            }
            if touched { changed.append(memory) }
        }
        name = newName
        // A game being counted has them at its table too.
        NotificationCenter.default.post(name: Player.renamed, object: nil, userInfo: ["old": old, "new": newName])
        return changed
    }

    /// Posted after a rename, with the "old" and the "new" name.
    static let renamed = Notification.Name("player.renamed")
}

/// One game night: who played, who won, a photo, the story, and the island it was played
/// on or the scores it was counted with.
@Model
final class GameMemory {
    /// The day of the game (start of day).
    var date: Date
    var winner: String
    /// Everyone at the table, by name. Nil for memories recorded before the app asked.
    var players: [String]?
    var title: String
    var note: String
    @Attribute(.externalStorage) var photo: Data?
    /// The island's `IslandConfig`, encoded. The island is rebuilt from it on demand.
    var boardData: Data?
    var createdAt: Date

    // What a party needs. All of it is optional: memories from before parties open as they were.

    /// A lasting id, the same on every phone of the party. Given when first needed.
    var uuid: String?
    /// In the party: everyone in it sees this memory and can comment. Nil counts as no.
    var shared: Bool?
    /// Who added it, by their iCloud user id, and the name they went by then.
    var authorID: String?
    var authorName: String?
    var modifiedAt: Date?
    /// The party server's own bookkeeping for this record.
    var cloudMeta: Data?

    // What other games add. Optional too: nil is a night of Catan.

    /// Which game it was, as `GameKind` keeps it. Read and set it through `kind`.
    var game: String?
    /// The game's `Scoreboard`, encoded.
    var scoreData: Data?

    /// Its place on the lines of the memories tab, given once and kept: see `Lines`. Only
    /// this phone's own; nil until it first hangs there.
    var hook: Int?

    // Who the names are. Optional too: memories from before ids were kept get them at launch.

    /// The lasting ids of `players`, in the same order: "" where the roster had nobody
    /// of that name. Read and set them through `seats`.
    var playerIDs: [String]?
    /// The lasting id of `winner`.
    var winnerID: String?

    init(date: Date, winner: String, players: [String]? = nil, title: String = "", note: String = "", photo: Data? = nil, board: IslandConfig? = nil) {
        self.date = date
        self.winner = winner
        self.players = players
        self.title = title
        self.note = note
        self.photo = photo
        self.boardData = board.flatMap { try? JSONEncoder().encode($0) }
        self.createdAt = Date()
        self.uuid = UUID().uuidString
    }

    var isShared: Bool { shared ?? false }

    /// The lasting id, made on the spot for a memory from before parties.
    var stableID: String {
        if let uuid { return uuid }
        let made = UUID().uuidString
        uuid = made
        return made
    }

    var board: IslandConfig? {
        get { boardData.flatMap { try? JSONDecoder().decode(IslandConfig.self, from: $0) } }
        set { boardData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// The points of a game that was counted in the app.
    var scores: Scoreboard? {
        get { scoreData.flatMap { try? JSONDecoder().decode(Scoreboard.self, from: $0) } }
        set { scoreData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// Everyone who won: `winner`, or all who share the win where the scores name them.
    var winners: [String] {
        // Only these games can be won by more than one; the others' scores need not be opened.
        guard scoreData != nil, kind.sharesWins, let all = scores?.winners, all.contains(winner) else { return [winner] }
        return all
    }

    /// "Deniz", or "Deniz and Ada".
    var winnerNames: String { winners.formatted(.list(type: .and)) }

    /// The title, or "Deniz won" when none was given.
    var displayTitle: String { title.isEmpty ? String(localized: "\(winnerNames) won") : title }

    /// Everyone at the table, the winner included: just the winner for older memories.
    var table: [String] { result.players }

    var result: GameResult { GameResult(winners: winners, players: players ?? []) }

    /// The names of the table with the players' lasting ids beside them.
    var seats: Seats {
        Seats(winner: winner, winnerID: winnerID, players: players, playerIDs: playerIDs)
    }

    /// The game as the standings count it: every player under the name the roster has
    /// for them now, found by id where the memory still carries an older name.
    func result(at seating: Seating) -> GameResult {
        seating.result(of: seats, winners: winners)
    }

    /// Keeps the ids of today's roster beside the names; `afresh` when the names were
    /// just set anew. True when that changed the memory.
    @discardableResult
    func seat(at seating: Seating, afresh: Bool = false) -> Bool {
        let stamped = seating.stamped(seats, afresh: afresh)
        guard stamped != seats else { return false }
        playerIDs = stamped.playerIDs
        winnerID = stamped.winnerID
        return true
    }
}

/// A few words under a shared memory, from someone in the party.
@Model
final class MemoryComment {
    var uuid: String
    /// The `uuid` of the memory it is written under.
    var memoryID: String
    /// Who wrote it, by their iCloud user id, and the name they went by then.
    var authorID: String?
    var authorName: String
    var text: String
    var createdAt: Date
    /// The party server's own bookkeeping for this record.
    var cloudMeta: Data?

    init(uuid: String = UUID().uuidString, memoryID: String, authorID: String?, authorName: String, text: String, createdAt: Date = Date()) {
        self.uuid = uuid
        self.memoryID = memoryID
        self.authorID = authorID
        self.authorName = authorName
        self.text = text
        self.createdAt = createdAt
    }
}

extension Standings {
    /// The roster's records over these memories, whatever order they come in.
    static func records(of roster: [Player], in memories: [GameMemory]) -> [PlayerRecord] {
        let seating = Seating(roster: roster)
        return records(roster: roster.map(\.name), games: oldestFirst(memories).map { $0.result(at: seating) })
    }

    /// The order the standings count in: by day, then by when the memory was written.
    static func oldestFirst(_ memories: [GameMemory]) -> [GameMemory] {
        memories.sorted { $0.date != $1.date ? $0.date < $1.date : $0.createdAt < $1.createdAt }
    }
}

extension Seating {
    init(roster: [Player]) {
        self.init(roster: roster.map(\.entry))
    }
}
