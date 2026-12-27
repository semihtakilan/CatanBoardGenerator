import Foundation

/// Four seats in two pairs: partners sit across from each other, so seats 0 and 2 play
/// against seats 1 and 3.
public enum Partners {
    public static let seats = 4
}

/// The score pad of Okey and 101 Okey, as it is kept on paper: a column for each player or
/// pair, a line for each hand, and whatever numbers the table agrees on.
///
/// The pad knows only what the paper does. In Okey everyone starts with 20, a finish takes
/// points off the others, and the highest total wins. In 101 the numbers are added up and the
/// lowest total wins. How a finish doubles is the table's own business.
public enum Yazboz {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case okey, okey101

        public var start: Int { self == .okey ? 20 : 0 }
        public var lowestWins: Bool { self == .okey101 }
    }

    /// What a finish takes off the others in Okey: an ordinary one first.
    public static let losses = [2, 4, 8]
    /// What showing the indicator's tile takes off them.
    public static let shown = 1
    public static let penalty = 101
    /// What is written most in 101.
    public static let usual = [-101, 202, 404]

    /// One line of the pad.
    public struct Line: Codable, Hashable, Sendable {
        /// By column. Nil where nothing is written.
        public var points: [Int?]
        /// Not a hand: a penalty, or the indicator shown.
        public var aside: Bool

        public init(_ points: [Int?], aside: Bool = false) {
            self.points = points
            self.aside = aside
        }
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

    public struct Game: Codable, Hashable, Sendable {
        public let kind: Kind
        /// In the order they sit.
        public private(set) var players: [String]
        public let partners: Bool
        public private(set) var lines: [Line] = []
        /// The line being written. It joins the others once every column has its number.
        public private(set) var open: [Int?]
        public private(set) var isOver = false

        public init(kind: Kind, players: [String], partners: Bool) {
            self.kind = kind
            self.players = players
            self.partners = partners && players.count == Partners.seats
            open = Array(repeating: nil, count: self.partners ? 2 : players.count)
        }

        public var columns: Int { open.count }

        /// Who a column belongs to.
        public func names(_ column: Int) -> [String] {
            partners ? [players[column], players[column + 2]] : [players[column]]
        }

        /// The hand being played, counted from one.
        public var handNumber: Int { hands + 1 }
        public var hands: Int { lines.filter { !$0.aside }.count }
        public var isEmpty: Bool { lines.isEmpty && open.allSatisfy { $0 == nil } }

        /// By column, the line being written included.
        public var totals: [Int] {
            (0..<columns).map { column in
                lines.reduce(kind.start + (open[column] ?? 0)) { $0 + ($1.points[column] ?? 0) }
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

        /// Writes a number: in a line already there, or in the open one when `line` is nil.
        public mutating func write(_ points: Int?, line: Int? = nil, column: Int) {
            guard !isOver, open.indices.contains(column) else { return }
            if let line {
                guard lines.indices.contains(line) else { return }
                lines[line].points[column] = points
            } else {
                open[column] = points
                if open.allSatisfy({ $0 != nil }) { closeLine() }
            }
        }

        /// Takes points off every column but one: a hand of Okey in one tap, or the indicator.
        public mutating func take(_ loss: Int, for column: Int, aside: Bool = false) {
            guard !isOver, open.indices.contains(column) else { return }
            lines.append(Line((0..<columns).map { $0 == column ? 0 : -loss }, aside: aside))
        }

        /// Writes a penalty for one column on a line of its own.
        public mutating func penalize(_ column: Int) {
            guard !isOver, open.indices.contains(column) else { return }
            lines.append(Line((0..<columns).map { $0 == column ? Yazboz.penalty : nil }, aside: true))
        }

        public var canUndo: Bool { isOver || !isEmpty }

        /// Takes back what was written last: the last number of the open line, or a line that
        /// was written in one tap. A line written number by number is opened again.
        public mutating func undo() {
            if isOver { isOver = false; return }
            if let last = open.lastIndex(where: { $0 != nil }) { open[last] = nil; return }
            guard let line = lines.popLast(), kind == .okey101, !line.aside else { return }
            open = line.points
            if let last = open.lastIndex(where: { $0 != nil }) { open[last] = nil }
        }

        /// The group is done. What is written of the open line counts.
        public mutating func finish() {
            guard !isEmpty, !isOver else { return }
            if open.contains(where: { $0 != nil }) { closeLine() }
            isOver = true
        }

        private mutating func closeLine() {
            lines.append(Line(open))
            open = Array(repeating: nil, count: columns)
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

        /// One entry for each hand: what was written beside it counts with the hand it was
        /// played in, and after the last hand with that one.
        private var rounds: [[Int]] {
            var rounds: [[Int]] = [], beside = Array(repeating: 0, count: columns)
            for line in lines {
                let sum = line.points.indices.map { beside[$0] + (line.points[$0] ?? 0) }
                if line.aside { beside = sum } else { rounds.append(sum); beside = beside.map { _ in 0 } }
            }
            if beside.contains(where: { $0 != 0 }) {
                if let last = rounds.popLast() { rounds.append(zip(last, beside).map(+)) } else { rounds = [beside] }
            }
            return rounds
        }

        public var scoreboard: Scoreboard {
            var board = Scoreboard(players: players, rounds: rounds.map { round in players.indices.map { round[$0 % columns] } },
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
