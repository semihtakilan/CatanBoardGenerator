import Foundation

/// The points of a finished game, round by round: what a memory keeps of a game that
/// was counted in the app. It knows nothing of any game's cards or rules.
public struct Scoreboard: Codable, Hashable, Sendable {
    /// The players, in the order they sat.
    public var players: [String]
    /// One entry per round: each player's points that round, in `players` order.
    public var rounds: [[Int]]
    /// What each entry of `rounds` is, for a game scored by kind of points and not by
    /// round: one key per entry ("trees", "fields"). Nil for a game played in rounds.
    public var rows: [String]?
    // Optional, all of them: scores kept by the versions before 1.3 say nothing of these,
    // and those versions read past them.

    /// The points everyone began with. Nil is none.
    public var start: Int?
    /// The lowest total wins. Nil counts as no.
    public var lowestWins: Bool?
    /// Everyone who won, where more than one did: partners, or players level to the end.
    public var winners: [String]?

    public init(players: [String], rounds: [[Int]], rows: [String]? = nil, start: Int? = nil, lowestWins: Bool? = nil, winners: [String]? = nil) {
        self.players = players
        self.rounds = rounds
        self.rows = rows
        self.start = start
        self.lowestWins = lowestWins
        self.winners = winners
    }

    public func total(of index: Int) -> Int {
        rounds.reduce(start ?? 0) { $0 + ($1.indices.contains(index) ? $1[index] : 0) }
    }

    public var totals: [Int] { players.indices.map(total(of:)) }

    public struct Place: Hashable, Sendable {
        public let name: String
        public let total: Int
        /// 1 for the leader. Players level on points share a place.
        public let rank: Int
    }

    /// The best total first; players level on points keep the order they sat in.
    public var places: [Place] {
        let sums = totals, low = lowestWins ?? false
        let order = players.indices.sorted { sums[$0] != sums[$1] ? (sums[$0] > sums[$1]) != low : $0 < $1 }
        var result: [Place] = []
        for (position, index) in order.enumerated() {
            let level = result.last.map { $0.total == sums[index] } ?? false
            result.append(Place(name: players[index], total: sums[index], rank: level ? result[position - 1].rank : position + 1))
        }
        return result
    }

    /// A player was renamed: the board follows.
    public mutating func rename(_ old: String, to new: String) {
        players = players.map { $0 == old ? new : $0 }
        winners = winners?.map { $0 == old ? new : $0 }
    }
}

/// Counting a game of Flip 7: a hand's points, and when the game is over.
///
/// A round: every player turns up number cards (0 to 12) and may get modifier cards.
/// A second card of a number busts the hand: no points. Otherwise the numbers are
/// added up, the ×2 card doubles that sum, the +2 … +10 cards are added after, and
/// seven different numbers earn 15 more. The game ends with the round in which
/// someone reaches 200; the highest total wins.
public enum Flip7 {
    public static let id = "flip7"
    public static let target = 200
    public static let sevenBonus = 15
    public static let fullHand = 7
    public static let numbers = Array(0...12)
    public static let adders = [2, 4, 6, 8, 10]

    /// What one player had in front of them when a round ended.
    public struct Hand: Codable, Hashable, Sendable {
        /// The number cards, lowest first. A hand holds each number once.
        public private(set) var numbers: [Int]
        /// The +2 … +10 cards, lowest first. The deck has one of each.
        public private(set) var adders: [Int]
        /// The ×2 card.
        public var doubled: Bool
        /// A number came twice: the hand scores nothing, whatever it holds.
        public var bust: Bool

        public init(numbers: [Int] = [], adders: [Int] = [], doubled: Bool = false, bust: Bool = false) {
            self.numbers = Array(Set(numbers.filter(Flip7.numbers.contains))).sorted().prefix(Flip7.fullHand).map { $0 }
            self.adders = Array(Set(adders.filter(Flip7.adders.contains))).sorted()
            self.doubled = doubled
            self.bust = bust
        }

        public static let busted = Hand(bust: true)

        /// Seven different numbers: the round ends and the hand earns the bonus.
        public var isFull: Bool { numbers.count >= Flip7.fullHand }

        /// The sum of the number cards, before anything else.
        public var numberSum: Int { numbers.reduce(0, +) }

        public var points: Int {
            guard !bust else { return 0 }
            return numberSum * (doubled ? 2 : 1) + adders.reduce(0, +) + (isFull ? Flip7.sevenBonus : 0)
        }

        /// Whether this number can be picked now: a full hand takes no eighth.
        public func canAdd(number: Int) -> Bool {
            !numbers.contains(number) && !isFull && Flip7.numbers.contains(number)
        }

        /// Picks the number, or puts it back. Picking cards takes back a bust.
        public mutating func toggle(number: Int) {
            if let index = numbers.firstIndex(of: number) {
                numbers.remove(at: index)
            } else if canAdd(number: number) {
                numbers = (numbers + [number]).sorted()
                bust = false
            }
        }

        public mutating func toggle(adder: Int) {
            if let index = adders.firstIndex(of: adder) {
                adders.remove(at: index)
            } else if Flip7.adders.contains(adder) {
                adders = (adders + [adder]).sorted()
                bust = false
            }
        }

        public mutating func toggleDoubled() {
            doubled.toggle()
            if doubled { bust = false }
        }
    }

    /// A game being counted.
    public struct Game: Codable, Hashable, Sendable {
        /// In the order they sit.
        public private(set) var players: [String]
        /// The finished rounds: each player's hand, in `players` order.
        public private(set) var rounds: [[Hand]]
        /// The round being played: nil until a player's hand is entered.
        public private(set) var current: [Hand?]

        public init(players: [String]) {
            self.players = players
            self.rounds = []
            self.current = Array(repeating: nil, count: players.count)
        }

        /// The round being played, counted from 1.
        public var roundNumber: Int { rounds.count + 1 }

        public func total(of index: Int) -> Int {
            rounds.reduce(0) { $0 + $1[index].points }
        }

        public var totals: [Int] { players.indices.map(total(of:)) }

        public mutating func set(_ hand: Hand?, for index: Int) {
            guard current.indices.contains(index), !isOver else { return }
            current[index] = hand
        }

        /// Every player's hand is in.
        public var roundIsComplete: Bool { !current.contains(where: { $0 == nil }) }

        /// No hand is in yet. Such a round can still be closed: everybody may have bust.
        public var roundIsEmpty: Bool { !current.contains(where: { $0 != nil }) }

        /// Closes the round. Nobody has to enter a hand that scored nothing: a player left
        /// without one gets no points for the round.
        public mutating func closeRound() {
            guard !isOver else { return }
            rounds.append(current.map { $0 ?? Hand() })
            current = Array(repeating: nil, count: players.count)
        }

        /// Takes the last finished round back, to be entered again.
        public mutating func reopenRound() {
            guard let last = rounds.popLast() else { return }
            current = last.map { Optional($0) }
        }

        /// Those with the highest total.
        public var leaders: [String] {
            let sums = totals
            guard let best = sums.max() else { return [] }
            return players.indices.filter { sums[$0] == best }.map { players[$0] }
        }

        /// Someone has reached the target and nobody shares the lead with them. While
        /// the lead is shared, another round is played.
        public var isOver: Bool {
            guard let best = totals.max(), best >= Flip7.target else { return false }
            return leaders.count == 1
        }

        public var winner: String? { isOver ? leaders.first : nil }

        /// A player was renamed while the game was on.
        public mutating func rename(_ old: String, to new: String) {
            players = players.map { $0 == old ? new : $0 }
        }

        public var scoreboard: Scoreboard {
            Scoreboard(players: players, rounds: rounds.map { $0.map(\.points) })
        }
    }
}
