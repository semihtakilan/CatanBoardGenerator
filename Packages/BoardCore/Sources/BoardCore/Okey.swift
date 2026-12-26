import Foundation

/// Four seats in two pairs: partners sit across from each other, so seats 0 and 2 play
/// against seats 1 and 3.
public enum Partners {
    public static let seats = 4

    /// The seat across the table.
    public static func across(_ seat: Int) -> Int { (seat + 2) % seats }
}

/// Keeping the score of Okey, hand by hand.
///
/// Everyone starts with 20 points. Whoever finishes a hand takes points off the others: 2,
/// or 4 when they finish by discarding the okey or with pairs. Showing the tile that matches
/// the indicator takes 1 off the others. The game ends when somebody has no points left, and
/// the highest total wins. Partners win and lose together.
public enum Okey {
    public static let id = "okey"
    public static let start = 20
    public static let shown = 1

    public enum Finish: String, Codable, Sendable, CaseIterable {
        case normal
        /// The okey was the last tile discarded.
        case okey
        case pairs
        case pairsOkey

        /// What it takes off each of the others. Pairs with the okey last is not in the
        /// written rules; both together count double here.
        public var loss: Int {
            switch self {
            case .normal: return 2
            case .okey, .pairs: return 4
            case .pairsOkey: return 8
            }
        }
    }

    /// One hand.
    public struct Hand: Codable, Hashable, Sendable {
        /// The seat that finished. Nil when the tiles ran out.
        public var finisher: Int?
        public var finish: Finish
        /// The seat that showed the tile matching the indicator.
        public var shower: Int?

        public init(finisher: Int? = nil, finish: Finish = .normal, shower: Int? = nil) {
            self.finisher = finisher
            self.finish = finish
            self.shower = shower
        }
    }

    public struct Game: Codable, Hashable, Sendable {
        /// In the order they sit.
        public private(set) var players: [String]
        public let partners: Bool
        public private(set) var hands: [Hand] = []
        /// The group stopped before anybody ran out of points.
        public private(set) var stopped = false

        public init(players: [String], partners: Bool) {
            self.players = players
            self.partners = partners && players.count == Partners.seats
        }

        public var handNumber: Int { hands.count + 1 }

        /// What a hand changes, by seat.
        public func points(of hand: Hand) -> [Int] {
            func safe(_ seat: Int, from other: Int) -> Bool { seat == other || (partners && seat == Partners.across(other)) }
            return players.indices.map { seat in
                var points = 0
                if let finisher = hand.finisher, !safe(seat, from: finisher) { points -= hand.finish.loss }
                if let shower = hand.shower, !safe(seat, from: shower) { points -= Okey.shown }
                return points
            }
        }

        public var totals: [Int] { board.totals }

        public mutating func add(_ hand: Hand) {
            guard !isOver else { return }
            hands.append(hand)
        }

        /// Takes the last hand back, or goes on with a game that was stopped.
        public mutating func undo() {
            if stopped { stopped = false } else { _ = hands.popLast() }
        }

        /// Puts the last hand right.
        public mutating func correct(_ hand: Hand) {
            guard !hands.isEmpty else { return }
            hands[hands.count - 1] = hand
        }

        /// Ends the game where it stands.
        public mutating func stop() {
            guard !hands.isEmpty, !isOver else { return }
            stopped = true
        }

        public var isOver: Bool { stopped || totals.contains { $0 <= 0 } }

        /// Everyone with the highest total: partners, or players level on points.
        public var winners: [String] { isOver ? board.first : [] }

        public mutating func rename(_ old: String, to new: String) {
            players = players.map { $0 == old ? new : $0 }
        }

        private var board: Scoreboard { Scoreboard(players: players, rounds: hands.map(points(of:)), start: Okey.start) }

        public var scoreboard: Scoreboard {
            var board = board
            board.winners = winners.count > 1 ? winners : nil
            return board
        }
    }
}

extension Scoreboard {
    /// Everyone in the first place.
    var first: [String] { places.filter { $0.rank == 1 }.map(\.name) }
}
