import Foundation

/// What a memory keeps of who sat at its table: the names, as the players were called
/// that night, and beside each name the lasting id of that player.
///
/// The name is what the memory shows. The id is what tells the player apart: a name can
/// change, and a memory written on another phone may still carry the old one.
public struct Seats: Equatable, Sendable {
    public var winner: String
    /// The lasting id of `winner`. Nil where the roster had nobody of that name.
    public var winnerID: String?
    /// Everyone at the table, by name. Nil for memories recorded before the app asked.
    public var players: [String]?
    /// The lasting ids of `players`, in the same order: "" where the roster had nobody
    /// of that name. Nil before ids were kept.
    public var playerIDs: [String]?

    public init(winner: String, winnerID: String? = nil, players: [String]? = nil, playerIDs: [String]? = nil) {
        self.winner = winner
        self.winnerID = winnerID
        self.players = players
        self.playerIDs = playerIDs
    }

    /// The ids of the players, when there is one for every name. A list of another
    /// length belongs to other names and says nothing about these.
    var matchingIDs: [String]? {
        guard let players, let playerIDs, players.count == playerIDs.count else { return nil }
        return playerIDs
    }

    /// The id kept beside this name, if any.
    public func id(beside name: String) -> String? {
        if let ids = matchingIDs, let at = players?.firstIndex(of: name), !ids[at].isEmpty { return ids[at] }
        if name == winner, let winnerID, !winnerID.isEmpty { return winnerID }
        return nil
    }
}

/// Finds the players of a roster in what memories keep of their tables.
public struct Seating: Sendable {
    private let roster: [PartyRules.Entry]
    /// The name each id goes by now.
    private let names: [String: String]

    public init(roster: [PartyRules.Entry]) {
        self.roster = roster
        names = Dictionary(roster.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    /// The player a seat belongs to: the one with the id kept beside the name, or else
    /// the one who goes by that name. Nil when the roster has nobody like them.
    public func id(for name: String, kept: String? = nil) -> String? {
        if let kept, names[kept] != nil { return kept }
        return roster.first { PartyRules.sameName($0.name, name) }?.id
    }

    /// The name that player goes by now. A name of nobody on the roster stays as it is.
    public func name(for name: String, kept: String? = nil) -> String {
        id(for: name, kept: kept).flatMap { names[$0] } ?? name
    }

    /// The game as the standings count it: every player under the name the roster has
    /// for them now. `winners` are the names of all who won, as the memory tells them.
    public func result(of seats: Seats, winners: [String]) -> GameResult {
        func now(_ name: String) -> String { self.name(for: name, kept: seats.id(beside: name)) }
        return GameResult(winners: winners.map(now), players: (seats.players ?? []).map(now))
    }

    /// The seats with the ids of today's roster beside the names.
    ///
    /// An id that is already there stays while the roster knows it, whatever the name
    /// says: that is how a renamed player is still found. One the roster no longer knows
    /// gives way to whoever goes by the name now, and stays where there is nobody.
    /// `afresh` forgets the ids first, for names that were just set anew.
    public func stamped(_ seats: Seats, afresh: Bool = false) -> Seats {
        var result = seats
        let kept = afresh ? nil : seats.matchingIDs
        result.playerIDs = seats.players.map { players in
            players.indices.map { at in
                let old = kept.map { $0[at] }.flatMap { $0.isEmpty ? nil : $0 }
                return id(for: players[at], kept: old) ?? old ?? ""
            }
        }
        let old = afresh ? nil : seats.winnerID.flatMap { $0.isEmpty ? nil : $0 }
        // Where the winner sits at the table, the two ids are one.
        let seat = seats.players?.firstIndex(of: seats.winner).flatMap { at in
            result.playerIDs.map { $0[at] }.flatMap { $0.isEmpty ? nil : $0 }
        }
        result.winnerID = seat ?? id(for: seats.winner, kept: old) ?? old
        return result
    }
}
