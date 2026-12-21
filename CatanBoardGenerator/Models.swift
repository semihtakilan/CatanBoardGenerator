import Foundation
import SwiftData
import BoardCore

/// Someone in the group, with a face. The roster grows on the players tab and from a
/// memory's "Kimler oynadı?" list. Memories know players by name, so a name is unique on
/// the roster and renaming a player renames them in every memory (see `rename`).
@Model
final class Player {
    var name: String
    var createdAt: Date
    /// A small square-ish JPEG; nil shows the name's first letter.
    @Attribute(.externalStorage) var photo: Data?

    init(name: String, createdAt: Date = Date(), photo: Data? = nil) {
        self.name = name
        self.createdAt = createdAt
        self.photo = photo
    }

    /// The roster stays small enough to pick from at a glance.
    static let rosterLimit = 20
    static let nameLimit = 16
    private static let turkish = Locale(identifier: "tr_TR")

    /// A typed name made fit for the roster: single spaces, a capital first letter by
    /// Turkish rules (ı → I, i → İ), no longer than `nameLimit`.
    static func tidy(_ typed: String) -> String {
        let joined = typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = String(joined.prefix(nameLimit)).trimmingCharacters(in: .whitespaces)
        return name.prefix(1).uppercased(with: turkish) + name.dropFirst()
    }

    /// Whether two names are the same player, whatever their capitals.
    static func same(_ a: String, _ b: String) -> Bool {
        a.lowercased(with: turkish) == b.lowercased(with: turkish)
    }

    /// Gives the player a new name, in every memory too.
    func rename(to newName: String, in memories: [GameMemory]) {
        let old = name
        guard old != newName else { return }
        for memory in memories {
            if memory.winner == old { memory.winner = newName }
            if let players = memory.players, players.contains(old) {
                memory.players = players.map { $0 == old ? newName : $0 }
            }
        }
        name = newName
    }
}

/// One game night: who played, who won, a photo, the story and the island it was played on.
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

    init(date: Date, winner: String, players: [String]? = nil, title: String = "", note: String = "", photo: Data? = nil, board: IslandConfig? = nil) {
        self.date = date
        self.winner = winner
        self.players = players
        self.title = title
        self.note = note
        self.photo = photo
        self.boardData = board.flatMap { try? JSONEncoder().encode($0) }
        self.createdAt = Date()
    }

    var board: IslandConfig? {
        get { boardData.flatMap { try? JSONDecoder().decode(IslandConfig.self, from: $0) } }
        set { boardData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// The title, or "Deniz kazandı" when none was given.
    var displayTitle: String { title.isEmpty ? "\(winner) kazandı" : title }

    /// Everyone at the table, the winner included: just the winner for older memories.
    var table: [String] { result.players }

    var result: GameResult { GameResult(winner: winner, players: players ?? []) }
}

extension Standings {
    /// The roster's records over these memories, whatever order they come in.
    static func records(of roster: [Player], in memories: [GameMemory]) -> [PlayerRecord] {
        records(roster: roster.map(\.name), games: oldestFirst(memories).map(\.result))
    }

    /// The order the standings count in: by day, then by when the memory was written.
    static func oldestFirst(_ memories: [GameMemory]) -> [GameMemory] {
        memories.sorted { $0.date != $1.date ? $0.date < $1.date : $0.createdAt < $1.createdAt }
    }
}
