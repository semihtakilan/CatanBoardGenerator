import Foundation

/// The end-of-game score sheet of Harmonies: every player counts what their own board
/// holds, and the sheet turns the counts into points.
///
/// Trees: a green token alone 1, on one brown 3, on two brown 7. Mountains: grey stacks
/// of one, two, three score 1, 3, 7, if they touch another mountain. Fields: 5 for every
/// group of two or more yellow tokens. Buildings: 5 for a red token with three different
/// colours around it. Water: on side A the longest river scores by its length, on side B
/// every island scores 5. Animal cards (and a spirit card) score what their own track
/// says. The highest total wins; level players are parted by animal cubes placed.
public enum Harmonies {
    public static let id = "harmonies"
    public static let maxPlayers = 4

    /// The side of the personal board everyone plays on: it decides how water scores.
    public enum Side: String, Codable, Sendable, CaseIterable {
        /// Side A: the longest river.
        case river
        /// Side B: islands.
        case islands
    }

    /// The lines of the sheet, in the order they are added up.
    public enum Row: String, Codable, Sendable, CaseIterable {
        case trees, mountains, fields, buildings, water, animals
    }

    public static let bush = 1, tree = 3, tallTree = 7
    public static let mountain = [1, 3, 7]
    public static let field = 5
    public static let building = 5
    public static let island = 5
    /// The 32 animal cards, each by the numbers on its track: what the card is worth once
    /// one, two, three… of its cubes are placed. The card scores the last number reached.
    /// Two independent lists of the cards agree on every track, and a third on every
    /// card's last number and cube count.
    public static let animalCards: [[Int]] = [
        [4, 9, 15], [4, 10, 16], [3, 6, 10, 16], [5, 10, 16],
        [2, 4, 6, 10, 15], [2, 4, 8, 13], [4, 10, 16], [5, 10, 16],
        [5, 10, 17], [5, 10, 17], [4, 9, 15], [5, 12],
        [8, 18], [5, 11], [5, 10, 17], [4, 9, 14],
        [4, 8, 13], [3, 6, 10, 15], [4, 10, 16], [5, 11, 18],
        [4, 10, 16], [3, 6, 10, 15], [4, 9, 16], [5, 11],
        [5, 11], [2, 5, 9, 14], [4, 9], [5, 12],
        [5, 10, 17], [6, 12], [2, 5, 8, 12, 17], [5, 11],
    ]

    /// Every number printed on an animal card: what a card can be worth, lowest first.
    /// A spirit card scores by a rule of its own, and may be worth any number.
    public static let cardValues = Set(animalCards.joined()).sorted()

    /// What the longest river is worth, by its tokens: 2, 5, 8, 11, 15 for two to six,
    /// and 4 more for each token after the sixth. One token is no river.
    public static func river(_ tokens: Int) -> Int {
        switch tokens {
        case ..<2: return 0
        case 2: return 2
        case 3: return 5
        case 4: return 8
        case 5: return 11
        case 6: return 15
        default: return 15 + (tokens - 6) * 4
        }
    }

    /// One player's counts.
    public struct Sheet: Codable, Hashable, Sendable {
        /// Green tokens alone, on one brown, on two brown.
        public var bushes = 0
        public var trees = 0
        public var tallTrees = 0
        /// Mountains that touch another mountain, by height: one, two, three tokens.
        public var mountains = [0, 0, 0]
        /// Groups of two or more yellow tokens.
        public var fields = 0
        /// Buildings with three different colours around them.
        public var buildings = 0
        /// The tokens of the longest river (side A), or the islands (side B).
        public var water = 0
        /// The points of each animal card, and of the spirit card.
        public var cards: [Int] = []

        public init() {}

        public func points(_ row: Row, side: Side) -> Int {
            switch row {
            case .trees: return bushes * Harmonies.bush + trees * Harmonies.tree + tallTrees * Harmonies.tallTree
            case .mountains: return zip(mountains, Harmonies.mountain).reduce(0) { $0 + $1.0 * $1.1 }
            case .fields: return fields * Harmonies.field
            case .buildings: return buildings * Harmonies.building
            case .water: return side == .river ? Harmonies.river(water) : water * Harmonies.island
            case .animals: return cards.reduce(0, +)
            }
        }

        public func total(side: Side) -> Int {
            Row.allCases.reduce(0) { $0 + points($1, side: side) }
        }
    }

    /// A game being scored: who played, on which side, and each player's sheet.
    public struct Game: Codable, Hashable, Sendable {
        public private(set) var players: [String]
        public let side: Side
        /// Nil until a player's sheet is filled in.
        public private(set) var sheets: [Sheet?]
        /// Animal cubes placed on the board: only asked of players level on points.
        public private(set) var cubes: [Int]
        /// Whom the group names when points and cubes are both level. By the rules such
        /// players share the win; a memory records one name.
        public private(set) var named: String?
        /// The sheets are done and the result is on show.
        public private(set) var closed = false

        public init(players: [String], side: Side) {
            self.players = players
            self.side = side
            self.sheets = Array(repeating: nil, count: players.count)
            self.cubes = Array(repeating: 0, count: players.count)
        }

        public mutating func set(_ sheet: Sheet?, for index: Int) {
            guard sheets.indices.contains(index) else { return }
            sheets[index] = sheet
            named = nil
        }

        public mutating func setCubes(_ count: Int, for index: Int) {
            guard cubes.indices.contains(index) else { return }
            cubes[index] = max(0, count)
            named = nil
        }

        /// Names the winner among players level on points and on cubes.
        public mutating func name(_ player: String) {
            guard level.count > 1, level.map({ players[$0] }).contains(player) else { return }
            named = player
        }

        public func total(of index: Int) -> Int { sheets[index]?.total(side: side) ?? 0 }
        public var totals: [Int] { players.indices.map(total(of:)) }

        /// Every sheet is in: the result can be shown.
        public var isComplete: Bool { !sheets.contains(where: { $0 == nil }) }
        public var missing: Int { sheets.filter { $0 == nil }.count }

        public mutating func close() {
            guard isComplete else { return }
            closed = true
        }

        /// Back to the sheets, to correct one.
        public mutating func reopen() {
            closed = false
        }

        /// Those with the highest total, by seat.
        public var leaders: [Int] {
            let sums = totals
            guard let best = sums.max() else { return [] }
            return players.indices.filter { sums[$0] == best }
        }

        /// Those still level after the cubes are counted: more than one means a shared win.
        public var level: [Int] {
            let top = leaders
            guard let most = top.map({ cubes[$0] }).max() else { return [] }
            return top.filter { cubes[$0] == most }
        }

        /// The winner: the highest total; among level players the one with the most
        /// animal cubes; and if that is level too, the one the group named.
        public var winner: String? {
            guard isComplete else { return nil }
            let still = level
            if still.count == 1 { return players[still[0]] }
            return named
        }

        public mutating func rename(_ old: String, to new: String) {
            players = players.map { $0 == old ? new : $0 }
            if named == old { named = new }
        }

        /// The points line by line, as a memory keeps them.
        public var scoreboard: Scoreboard {
            Scoreboard(players: players,
                       rounds: Row.allCases.map { row in players.indices.map { sheets[$0]?.points(row, side: side) ?? 0 } },
                       rows: Row.allCases.map(\.rawValue))
        }
    }
}
