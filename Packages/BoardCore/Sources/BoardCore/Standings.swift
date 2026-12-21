import Foundation

/// One finished game, as the standings need it.
public struct GameResult: Equatable, Sendable {
    public let winner: String
    /// Everyone at the table, the winner included.
    public let players: [String]

    /// A game recorded with only its winner still counts as a game for the winner.
    public init(winner: String, players: [String] = []) {
        self.winner = winner
        self.players = players.contains(winner) ? players : players + [winner]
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
                if name == game.winner {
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

    /// Everyone who shares the most wins. Nobody leads before the first win.
    public static func leaders(_ records: [PlayerRecord]) -> Set<String> {
        let best = records.map(\.wins).max() ?? 0
        guard best > 0 else { return [] }
        return Set(records.filter { $0.wins == best }.map(\.name))
    }
}
