import Foundation

/// Four seats in two pairs: partners sit across from each other, so seats 0 and 2 play
/// against seats 1 and 3.
public enum Partners {
    public static let seats = 4
}

/// The score pad of Okey and 101 Okey, as it is kept on paper: a column for each player or
/// pair, the hands written from the top down, and the penalties piece by piece at the foot,
/// each at the moment it is earned. The total stands under both.
///
/// The pad knows only what the paper does. In Okey everyone starts with 20, a finish takes
/// points off the others, and the highest total wins. In 101 the numbers are added up and the
/// lowest total wins. How a finish doubles is the table's own business.
public enum Yazboz {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case okey, okey101

        public var start: Int { self == .okey ? 20 : 0 }
        public var lowestWins: Bool { self == .okey101 }
        /// What the line of the pieces is called where a finished game is kept.
        public var pieces: String { self == .okey ? "indicator" : "penalties" }
    }

    /// What a finish takes off the others in Okey: an ordinary one first.
    public static let losses = [2, 4, 8]
    /// What showing the indicator's tile takes off them.
    public static let shown = 1
    public static let penalty = 101
    /// What is written most at the end of a hand of 101.
    public static let usual = [-101, -202, 202, 404]

    /// A place on the pad.
    public enum Spot: Hashable, Sendable {
        /// The line being written.
        case open
        case line(Int)
        /// One of the pieces at the foot.
        case piece(Int)
    }

    /// Adds up what was typed in one place: "30+202", "-101".
    public static func sum(_ typed: String) -> Int? {
        var total = 0, sign = 1, digits = "", found = false
        func close() {
            if let number = Int(digits) { total += sign * number; found = true }
            digits = ""
        }
        for character in typed {
            switch character {
            case "+": close(); sign = 1
            case "-", "−": close(); sign = -1
            default: digits.append(character)
            }
        }
        close()
        return found ? total : nil
    }

    /// What is written on a pad.
    private struct Page: Codable, Hashable, Sendable {
        /// The hands, by column.
        var lines: [[Int]] = []
        /// The line being written. It joins the others once every column has its number.
        var open: [Int?]
        /// The pieces at the foot, by column: penalties in 101, the indicator shown in Okey.
        var pieces: [[Int]]
        var isOver = false
    }

    public struct Game: Codable, Hashable, Sendable {
        public let kind: Kind
        /// In the order they sit.
        public private(set) var players: [String]
        public let partners: Bool
        private var page: Page
        /// The pad before each of the last things written, to take them back.
        private var before: [Page] = []

        public init(kind: Kind, players: [String], partners: Bool) {
            self.kind = kind
            self.players = players
            self.partners = partners && players.count == Partners.seats
            let columns = self.partners ? 2 : players.count
            page = Page(open: Array(repeating: nil, count: columns), pieces: Array(repeating: [], count: columns))
        }

        public var lines: [[Int]] { page.lines }
        public var open: [Int?] { page.open }
        public var pieces: [[Int]] { page.pieces }
        public var isOver: Bool { page.isOver }
        public var columns: Int { page.open.count }

        /// Who a column belongs to.
        public func names(_ column: Int) -> [String] {
            partners ? [players[column], players[column + 2]] : [players[column]]
        }

        public var hands: Int { lines.count }
        /// The hand being played, counted from one.
        public var handNumber: Int { hands + 1 }
        public var isEmpty: Bool { lines.isEmpty && open.allSatisfy { $0 == nil } && pieces.allSatisfy(\.isEmpty) }

        /// By column, everything on the pad.
        public var totals: [Int] {
            (0..<columns).map { column in
                lines.reduce(kind.start + (open[column] ?? 0) + pieces[column].reduce(0, +)) { $0 + $1[column] }
            }
        }

        /// The columns in front. None while nothing is written.
        public var leading: Set<Int> {
            let totals = totals
            guard !isEmpty, let best = kind.lowestWins ? totals.min() : totals.max() else { return [] }
            return Set(totals.indices.filter { totals[$0] == best })
        }

        /// Somebody in Okey has no points left, which ends the game at most tables.
        public var ranOut: Bool { kind == .okey && totals.contains { $0 <= 0 } }

        /// What stands at a place.
        public func number(at spot: Spot, column: Int) -> Int? {
            guard page.open.indices.contains(column) else { return nil }
            switch spot {
            case .open: return open[column]
            case .line(let line): return lines.indices.contains(line) ? lines[line][column] : nil
            case .piece(let index): return pieces[column].indices.contains(index) ? pieces[column][index] : nil
            }
        }

        private mutating func change(_ write: (inout Page) -> Void) {
            var next = page
            write(&next)
            guard next != page else { return }
            before = before.suffix(39) + [page]
            page = next
        }

        /// Writes a number at a place, or rubs it out with nil. A piece rubbed out is gone.
        public mutating func write(_ points: Int?, at spot: Spot = .open, column: Int) {
            guard !isOver, open.indices.contains(column) else { return }
            change { page in
                switch spot {
                case .open:
                    page.open[column] = points
                    if !page.open.contains(nil) { Game.closeLine(&page) }
                case .line(let line):
                    if page.lines.indices.contains(line) { page.lines[line][column] = points ?? 0 }
                case .piece(let index):
                    guard page.pieces[column].indices.contains(index) else { return }
                    if let points, points != 0 { page.pieces[column][index] = points } else { page.pieces[column].remove(at: index) }
                }
            }
        }

        /// Takes points off every column but one: a hand of Okey in one tap.
        public mutating func finished(_ column: Int, taking loss: Int) {
            guard !isOver, open.indices.contains(column) else { return }
            change { page in page.lines.append(page.open.indices.map { $0 == column ? 0 : -loss }) }
        }

        /// The indicator's tile was shown: a piece off everyone else.
        public mutating func showed(_ column: Int) {
            guard !isOver, open.indices.contains(column) else { return }
            change { page in for other in page.pieces.indices where other != column { page.pieces[other].append(-Yazboz.shown) } }
        }

        /// One more penalty at the foot of a column.
        public mutating func penalize(_ column: Int) {
            guard !isOver, open.indices.contains(column) else { return }
            change { $0.pieces[column].append(Yazboz.penalty) }
        }

        public var canUndo: Bool { !before.isEmpty }

        /// Takes back what was written last, whatever it was.
        public mutating func undo() {
            if let last = before.popLast() { page = last }
        }

        /// The group is done. What is written of the open line counts.
        public mutating func finish() {
            guard !isEmpty, !isOver else { return }
            change { page in
                if page.open.contains(where: { $0 != nil }) { Game.closeLine(&page) }
                page.isOver = true
            }
        }

        private static func closeLine(_ page: inout Page) {
            page.lines.append(page.open.map { $0 ?? 0 })
            page.open = page.open.map { _ in nil }
        }

        /// Everyone in front: partners, or players level on points.
        public var winners: [String] {
            guard isOver else { return [] }
            let first = leading
            return players.indices.filter { first.contains($0 % columns) }.map { players[$0] }
        }

        public mutating func rename(_ old: String, to new: String) {
            players = players.map { $0 == old ? new : $0 }
        }

        /// A line for each hand, and one under them for the pieces if there are any.
        public var scoreboard: Scoreboard {
            var rounds = lines, rows: [String]?
            if pieces.contains(where: { !$0.isEmpty }) {
                rounds.append(pieces.map { $0.reduce(0, +) })
                rows = lines.indices.map { "\($0 + 1)" } + [kind.pieces]
            }
            var board = Scoreboard(players: players, rounds: rounds.map { round in players.indices.map { round[$0 % columns] } }, rows: rows,
                                   start: kind == .okey ? kind.start : nil, lowestWins: kind.lowestWins ? true : nil)
            board.winners = winners.count > 1 ? winners : nil
            return board
        }
    }

    /// The pads on the table: each of the two games keeps its own.
    public struct Pads: Codable, Hashable, Sendable {
        private var games: [String: Game] = [:]

        public init() {}

        public subscript(kind: Kind) -> Game? {
            get { games[kind.rawValue] }
            set { games[kind.rawValue] = newValue }
        }

        public mutating func rename(_ old: String, to new: String) {
            for key in games.keys { games[key]?.rename(old, to: new) }
        }
    }
}

extension Scoreboard {
    /// Everyone in the first place.
    var first: [String] { places.filter { $0.rank == 1 }.map(\.name) }
}
