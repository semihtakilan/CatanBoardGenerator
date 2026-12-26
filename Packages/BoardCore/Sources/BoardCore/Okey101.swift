import Foundation

/// Keeping the score of 101 Okey, hand by hand.
///
/// Points are bad: the lowest total wins after an agreed number of hands. Whoever finishes
/// writes −101. Those who opened write the sum of the tiles left in their hand, twice that if
/// they opened with pairs, and 101 for every okey they still hold. Those who never opened
/// write 202. A finish with the okey or with pairs, or straight from the hand before anybody
/// opened, doubles the whole hand; two of them at once double it twice. Mistakes at the table
/// cost 101 each. The partner of the one who finished writes nothing, and partners' points
/// are added together.
///
/// Tables differ over the doubling, so it can be left out, and any player's points for a
/// hand can be written by hand.
public enum Okey101 {
    public static let id = "okey101"
    public static let base = 101
    public static let unopened = 202
    public static let lengths = 1...30
    public static let usualLength = 11

    public enum Finish: String, Codable, Sendable, CaseIterable {
        case normal
        /// The okey was the last tile discarded.
        case okey
        case pairs
        case pairsOkey
        /// Everything put down in one turn, before anybody had opened.
        case straight
        case straightOkey

        public var factor: Int {
            switch self {
            case .normal: return 1
            case .okey, .pairs, .straight: return 2
            case .pairsOkey, .straightOkey: return 4
            }
        }

        /// Nobody else can have opened.
        public var nobodyOpened: Bool { self == .straight || self == .straightOkey }
    }

    public enum Opening: String, Codable, Sendable, CaseIterable {
        case none, runs, pairs
    }

    /// What one player had left when the hand ended.
    public struct Rest: Codable, Hashable, Sendable {
        public var opening: Opening
        /// The sum of the tiles left, without okeys.
        public var tiles: Int
        /// The okeys left.
        public var okeys: Int
        /// The points as the group wrote them, whatever the rest says.
        public var written: Int?

        public init(opening: Opening = .none, tiles: Int = 0, okeys: Int = 0, written: Int? = nil) {
            self.opening = opening
            self.tiles = tiles
            self.okeys = okeys
            self.written = written
        }
    }

    public struct Hand: Codable, Hashable, Sendable {
        /// The seat that finished. Nil when the tiles ran out.
        public var finisher: Int?
        public var finish: Finish
        public var rests: [Rest]
        /// Mistakes made while it was played, by seat.
        public var mistakes: [Int]

        public init(finisher: Int?, finish: Finish = .normal, rests: [Rest], mistakes: [Int]? = nil) {
            self.finisher = finisher
            self.finish = finish
            self.rests = rests
            self.mistakes = mistakes ?? rests.map { _ in 0 }
        }
    }

    public struct Game: Codable, Hashable, Sendable {
        /// In the order they sit.
        public private(set) var players: [String]
        public let partners: Bool
        /// How many hands are played.
        public let length: Int
        /// Special finishes double the hand.
        public let doubling: Bool
        public private(set) var hands: [Hand] = []
        /// Mistakes in the hand being played, by seat.
        public private(set) var mistakes: [Int]
        /// The group stopped before the last hand.
        public private(set) var stopped = false

        public init(players: [String], partners: Bool, length: Int = Okey101.usualLength, doubling: Bool = true) {
            self.players = players
            self.partners = partners && players.count == Partners.seats
            self.length = min(max(length, Okey101.lengths.lowerBound), Okey101.lengths.upperBound)
            self.doubling = doubling
            self.mistakes = players.map { _ in 0 }
        }

        public var handNumber: Int { hands.count + 1 }

        /// What a hand is worth to each seat alone, before partners are added together.
        public func points(of hand: Hand) -> [Int] {
            let factor = doubling && hand.finisher != nil ? hand.finish.factor : 1
            // The tiles ran out and nobody had opened: the hand is dealt again.
            let empty = hand.finisher == nil && hand.rests.allSatisfy { $0.opening == .none }
            return players.indices.map { seat in
                guard hand.rests.indices.contains(seat), hand.mistakes.indices.contains(seat) else { return 0 }
                let rest = hand.rests[seat]
                if let written = rest.written { return written }
                let penalty = hand.mistakes[seat] * Okey101.base
                if let finisher = hand.finisher {
                    if seat == finisher { return penalty - Okey101.base * factor }
                    if partners && seat == Partners.across(finisher) { return penalty }
                }
                if empty { return penalty }
                switch hand.finisher != nil && hand.finish.nobodyOpened ? .none : rest.opening {
                case .none: return penalty + Okey101.unopened * factor
                case .runs: return penalty + rest.tiles * factor + rest.okeys * Okey101.base
                case .pairs: return penalty + rest.tiles * 2 * factor + rest.okeys * Okey101.base
                }
            }
        }

        /// What a hand adds to each player's total: partners write their sum.
        public func added(by hand: Hand) -> [Int] {
            let own = points(of: hand)
            return partners ? own.indices.map { own[$0] + own[Partners.across($0)] } : own
        }

        public var totals: [Int] { board.totals }

        public mutating func addMistake(_ change: Int, for seat: Int) {
            guard mistakes.indices.contains(seat), !isOver else { return }
            mistakes[seat] = max(0, mistakes[seat] + change)
        }

        /// Ends the hand being played. Its mistakes are those counted during it.
        public mutating func close(finisher: Int?, finish: Finish, rests: [Rest]) {
            guard !isOver, rests.count == players.count else { return }
            hands.append(Hand(finisher: finisher, finish: finish, rests: rests, mistakes: mistakes))
            mistakes = players.map { _ in 0 }
        }

        /// Takes the last hand back, its mistakes with it, or goes on with a game that was
        /// stopped.
        public mutating func undo() {
            if stopped {
                stopped = false
            } else if let last = hands.popLast() {
                // Mistakes already counted in the hand after it are not lost.
                mistakes = zip(mistakes, last.mistakes).map(+)
            }
        }

        /// Puts the last hand right. The mistakes made in it stay.
        public mutating func correct(finisher: Int?, finish: Finish, rests: [Rest]) {
            guard let last = hands.last, rests.count == players.count else { return }
            hands[hands.count - 1] = Hand(finisher: finisher, finish: finish, rests: rests, mistakes: last.mistakes)
        }

        /// Ends the game where it stands.
        public mutating func stop() {
            guard !hands.isEmpty, !isOver else { return }
            stopped = true
        }

        public var isOver: Bool { stopped || hands.count >= length }

        /// Everyone with the lowest total: partners, or players level on points.
        public var winners: [String] { isOver ? board.first : [] }

        public mutating func rename(_ old: String, to new: String) {
            players = players.map { $0 == old ? new : $0 }
        }

        private var board: Scoreboard { Scoreboard(players: players, rounds: hands.map(added(by:)), lowestWins: true) }

        public var scoreboard: Scoreboard {
            var board = board
            board.winners = winners.count > 1 ? winners : nil
            return board
        }
    }
}
