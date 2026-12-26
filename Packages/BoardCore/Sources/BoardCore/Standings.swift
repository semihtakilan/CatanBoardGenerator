import Foundation

/// One finished game, as the standings need it.
public struct GameResult: Equatable, Sendable {
    /// Whoever won: one player, or all who share the win.
    public let winners: [String]
    /// Everyone at the table, the winners included.
    public let players: [String]

    /// A game recorded with only its winner still counts as a game for the winner.
    public init(winner: String, players: [String] = []) {
        self.init(winners: [winner], players: players)
    }

    public init(winners: [String], players: [String] = []) {
        self.winners = winners
        self.players = players + winners.filter { !players.contains($0) }
    }
}

/// One player's record over a run of games.
public struct PlayerRecord: Equatable, Identifiable, Sendable {
    public let name: String
    public var games = 0
    public var wins = 0
    /// Wins in a row, up to the latest game they played.
    public var streak = 0
    public var bestStreak = 0
    /// Where their latest win is in the games given.
    public var lastWin: Int?

    public var id: String { name }

    /// Wins per game played, from 0 to 1. Nil before their first game.
    public var winRate: Double? { games > 0 ? Double(wins) / Double(games) : nil }

    public init(name: String) {
        self.name = name
    }
}

public enum Standings {
    /// The record of each name on the roster, in the roster's order. The games run from
    /// the oldest to the newest. Names in the games that are not on the roster are left out.
    public static func records(roster: [String], games: [GameResult]) -> [PlayerRecord] {
        var records = roster.map { PlayerRecord(name: $0) }
        var place: [String: Int] = [:]
        for (index, name) in roster.enumerated() where place[name] == nil { place[name] = index }

        for (index, game) in games.enumerated() {
            for name in Set(game.players) {
                guard let at = place[name] else { continue }
                records[at].games += 1
                if game.winners.contains(name) {
                    records[at].wins += 1
                    records[at].streak += 1
                    records[at].bestStreak = max(records[at].bestStreak, records[at].streak)
                    records[at].lastWin = index
                } else {
                    records[at].streak = 0
                }
            }
        }
        return records
    }

    /// Most wins first, then the better win rate, then more games. The order given breaks ties.
    public static func ranked(_ records: [PlayerRecord]) -> [PlayerRecord] {
        records.enumerated().sorted { a, b in
            if a.element.wins != b.element.wins { return a.element.wins > b.element.wins }
            let rateA = a.element.winRate ?? -1, rateB = b.element.winRate ?? -1
            if rateA != rateB { return rateA > rateB }
            if a.element.games != b.element.games { return a.element.games > b.element.games }
            return a.offset < b.offset
        }
        .map(\.element)
    }

    /// The ranked records with the place each one holds. Equals share a place and the next
    /// one down is as far on as there are people before it: 1, 1, 3. Nobody holds a place
    /// before their first game.
    public static func places(_ records: [PlayerRecord]) -> [(record: PlayerRecord, rank: Int?)] {
        var places: [(record: PlayerRecord, rank: Int?)] = []
        for (index, record) in ranked(records).enumerated() {
            if record.games == 0 {
                places.append((record, nil))
            } else if let before = places.last, before.record.wins == record.wins, before.record.games == record.games {
                places.append((record, before.rank))
            } else {
                places.append((record, index + 1))
            }
        }
        return places
    }

    /// Everyone who shares the most wins. Nobody leads before the first win.
    public static func leaders(_ records: [PlayerRecord]) -> Set<String> {
        let best = records.map(\.wins).max() ?? 0
        guard best > 0 else { return [] }
        return Set(records.filter { $0.wins == best }.map(\.name))
    }
}
