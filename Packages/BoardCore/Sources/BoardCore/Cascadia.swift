import Foundation

/// The end-of-game score sheet of Cascadia: every player counts what their own land holds,
/// and the sheet turns the counts into points.
///
/// Each of the five animals scores by the card laid out for it that night, one of four, or
/// all of them by one simpler card. Each of the five habitats scores a point for every tile
/// of its largest stretch, and more for whoever has the largest one at the table. A nature
/// token left over is worth a point. The highest total wins; level players are parted by
/// nature tokens, and share the win if those are level too.
public enum Cascadia {
    public static let id = "cascadia"
    public static let maxPlayers = 4

    public enum Animal: String, Codable, Sendable, CaseIterable {
        case bear, elk, salmon, hawk, fox
    }

    public enum Habitat: String, Codable, Sendable, CaseIterable {
        case mountains, forests, prairies, wetlands, rivers
    }

    public enum Card: String, Codable, Sendable, CaseIterable {
        case a, b, c, d
        /// One card for all five animals, for a first game and for one step up from it.
        case family, intermediate

        /// The four cards an animal has of its own.
        public static let own: [Card] = [.a, .b, .c, .d]
    }

    /// How a card scores.
    public enum Rule: Hashable, Sendable {
        /// Every group is worth points by its size: the sizes the card names, and their points.
        /// The last size may stand for all larger ones. `all` is added once every size is there.
        case groups(first: Int, points: [Int], open: Bool, all: Int)
        /// One number, worth what the table says: the points for none, one, two…
        case table([Int])
        /// One number, each worth the same.
        case each(Int)

        /// How many counts a player gives for it.
        public var counts: Int {
            if case .groups(_, let points, _, _) = self { return points.count }
            return 1
        }

        public func points(_ counts: [Int]) -> Int {
            switch self {
            case .groups(_, let points, _, let all):
                let sum = zip(counts, points).reduce(0) { $0 + $1.0 * $1.1 }
                return sum + (all > 0 && counts.count == points.count && !counts.contains(0) ? all : 0)
            case .table(let table):
                let count = counts.first ?? 0
                return table[min(max(count, 0), table.count - 1)]
            case .each(let points):
                return (counts.first ?? 0) * points
            }
        }
    }

    /// The cards' numbers. Two independent write-ups of the cards agree on all of them, but
    /// for the intermediate card, which only one of them gives.
    public static func rule(_ animal: Animal, _ card: Card) -> Rule {
        func groups(_ first: Int, _ points: [Int], open: Bool = false, all: Int = 0) -> Rule {
            .groups(first: first, points: points, open: open, all: all)
        }
        switch (animal, card) {
        case (_, .family): return groups(1, [2, 5, 9], open: true)
        case (_, .intermediate): return groups(2, [5, 8, 12], open: true)
        // Pairs of bears; groups of exactly three; groups of one to three, and 3 more for all
        // three sizes; groups of two to four.
        case (.bear, .a): return .table([0, 4, 11, 19, 27])
        case (.bear, .b): return groups(3, [10])
        case (.bear, .c): return groups(1, [2, 5, 8], all: 3)
        case (.bear, .d): return groups(2, [5, 8, 13])
        // Straight lines; shapes; groups of any shape; rings.
        case (.elk, .a), (.elk, .b): return groups(1, [2, 5, 9, 13])
        case (.elk, .c): return groups(1, [2, 4, 7, 10, 14, 18, 23, 28], open: true)
        case (.elk, .d): return groups(1, [2, 5, 8, 12, 16, 21])
        // Runs by their length; and a point for every salmon in a run and animal beside it.
        case (.salmon, .a): return groups(1, [2, 5, 8, 12, 16, 20, 25], open: true)
        case (.salmon, .b): return groups(1, [2, 4, 9, 11, 17], open: true)
        case (.salmon, .c): return groups(3, [10, 12, 15], open: true)
        case (.salmon, .d): return .each(1)
        // Hawks alone; hawks alone that see another; lines of sight; pairs by the kinds between.
        case (.hawk, .a): return .table([0, 2, 5, 8, 11, 14, 18, 22, 26])
        case (.hawk, .b): return .table([0, 0, 5, 9, 12, 16, 20, 24, 28])
        case (.hawk, .c): return .each(3)
        case (.hawk, .d): return groups(1, [4, 7, 9], open: true)
        // Each fox by its neighbours: kinds, pairs of a kind, the most of one kind; and two
        // foxes together by the pairs around them.
        case (.fox, .a): return groups(1, [1, 2, 3, 4, 5])
        case (.fox, .b): return groups(1, [3, 5, 7])
        case (.fox, .c): return groups(1, [1, 2, 3, 4, 5, 6])
        case (.fox, .d): return groups(1, [5, 7, 9, 11])
        }
    }

    /// The card of each animal, in the order of `Animal.allCases`.
    public struct Cards: Codable, Hashable, Sendable {
        private var cards: [Card]

        public init(_ all: Card = .a) { cards = Animal.allCases.map { _ in all } }

        public subscript(animal: Animal) -> Card {
            get {
                let index = Animal.allCases.firstIndex(of: animal)!
                return cards.indices.contains(index) ? cards[index] : .a
            }
            set {
                let index = Animal.allCases.firstIndex(of: animal)!
                if cards.indices.contains(index) { cards[index] = newValue }
            }
        }

        /// The one card all animals score by, if it is one of those.
        public var shared: Card? {
            let first = self[.bear]
            return Card.own.contains(first) ? nil : first
        }

        /// "A B C D A", or nil for a shared card.
        public var letters: String? {
            shared == nil ? Animal.allCases.map { self[$0].rawValue.uppercased() }.joined(separator: " ") : nil
        }
    }

    /// The lines of the sheet, in the order they are added up.
    public enum Row: String, Codable, Sendable, CaseIterable {
        case bear, elk, salmon, hawk, fox, habitats, largest, tokens
    }

    /// One player's counts.
    public struct Sheet: Codable, Hashable, Sendable {
        /// By animal, in the order of `Animal.allCases`: as many counts as its card asks for.
        public private(set) var animals: [[Int]]
        /// The tiles of the largest stretch of each habitat, in the order of `Habitat.allCases`.
        public private(set) var habitats: [Int]
        /// Nature tokens left over.
        public var tokens = 0

        public init(cards: Cards) {
            animals = Animal.allCases.map { Array(repeating: 0, count: Cascadia.rule($0, cards[$0]).counts) }
            habitats = Habitat.allCases.map { _ in 0 }
        }

        public subscript(animal: Animal) -> [Int] {
            get { animals[Animal.allCases.firstIndex(of: animal)!] }
            set { animals[Animal.allCases.firstIndex(of: animal)!] = newValue.map { max(0, $0) } }
        }

        public subscript(habitat: Habitat) -> Int {
            get { habitats[Habitat.allCases.firstIndex(of: habitat)!] }
            set { habitats[Habitat.allCases.firstIndex(of: habitat)!] = max(0, newValue) }
        }

        public func points(_ animal: Animal, cards: Cards) -> Int {
            Cascadia.rule(animal, cards[animal]).points(self[animal])
        }

        /// Everything the sheet alone can tell: all but the points for the largest habitats.
        public func subtotal(cards: Cards) -> Int {
            Animal.allCases.reduce(0) { $0 + points($1, cards: cards) } + habitats.reduce(0, +) + tokens
        }
    }

    /// What the largest stretch of a habitat earns, by seat. Two players: 2 for the larger, 1
    /// each if level. Three or four: 3 for the largest and 1 for the second; two level at the
    /// top get 2 each and three or more 1 each, with nothing for the second; players level in
    /// the second place get nothing.
    public static func largest(_ sizes: [Int]) -> [Int] {
        guard sizes.count > 1, let top = sizes.max(), top > 0 else { return sizes.map { _ in 0 } }
        let leaders = sizes.filter { $0 == top }.count
        if sizes.count == 2 { return sizes.map { $0 == top ? (leaders == 1 ? 2 : 1) : 0 } }
        guard leaders == 1 else { return sizes.map { $0 == top ? (leaders == 2 ? 2 : 1) : 0 } }
        let second = sizes.filter { $0 < top }.max() ?? 0
        let alone = second > 0 && sizes.filter { $0 == second }.count == 1
        return sizes.map { $0 == top ? 3 : (alone && $0 == second ? 1 : 0) }
    }

    /// A game being scored: who played, by which cards, and each player's sheet.
    public struct Game: Codable, Hashable, Sendable {
        public private(set) var players: [String]
        public let cards: Cards
        /// Points for the largest habitats are counted. A first game may leave them out.
        public let comparing: Bool
        /// Nil until a player's sheet is filled in.
        public private(set) var sheets: [Sheet?]
        /// The sheets are done and the result is on show.
        public private(set) var closed = false

        public init(players: [String], cards: Cards, comparing: Bool = true) {
            self.players = players
            self.cards = cards
            self.comparing = comparing
            self.sheets = Array(repeating: nil, count: players.count)
        }

        public mutating func set(_ sheet: Sheet?, for index: Int) {
            guard sheets.indices.contains(index) else { return }
            sheets[index] = sheet
        }

        public var isComplete: Bool { !sheets.contains(where: { $0 == nil }) }
        public var missing: Int { sheets.filter { $0 == nil }.count }

        public mutating func close() {
            guard isComplete else { return }
            closed = true
        }

        public mutating func reopen() { closed = false }

        /// What the largest habitats earn each player. Known once every sheet is in.
        public var bonuses: [Int] {
            guard comparing, isComplete else { return players.map { _ in 0 } }
            return Habitat.allCases.reduce(players.map { _ in 0 }) { sums, habitat in
                zip(sums, Cascadia.largest(sheets.map { $0?[habitat] ?? 0 })).map(+)
            }
        }

        private func points(_ row: Row) -> [Int] {
            switch row {
            case .habitats: return sheets.map { $0?.habitats.reduce(0, +) ?? 0 }
            case .largest: return bonuses
            case .tokens: return sheets.map { $0?.tokens ?? 0 }
            case .bear, .elk, .salmon, .hawk, .fox:
                let animal = Animal(rawValue: row.rawValue)!
                return sheets.map { $0?.points(animal, cards: cards) ?? 0 }
            }
        }

        private var rows: [Row] { Row.allCases.filter { $0 != .largest || comparing } }

        private var board: Scoreboard { Scoreboard(players: players, rounds: rows.map(points), rows: rows.map(\.rawValue)) }

        public var totals: [Int] { board.totals }

        /// The nature tokens had to part players level on points.
        public var tokensDecided: Bool { isComplete && board.first.count > winners.count }

        /// The highest total; among level players the most nature tokens; and if those are
        /// level too, all of them.
        public var winners: [String] {
            guard isComplete else { return [] }
            let first = Set(board.first)
            let level = players.indices.filter { first.contains(players[$0]) }
            let most = level.map { sheets[$0]?.tokens ?? 0 }.max() ?? 0
            return level.filter { sheets[$0]?.tokens ?? 0 == most }.map { players[$0] }
        }

        public mutating func rename(_ old: String, to new: String) {
            players = players.map { $0 == old ? new : $0 }
        }

        /// The points line by line, as a memory keeps them. Winners are named wherever the
        /// totals alone would crown somebody else too.
        public var scoreboard: Scoreboard {
            var board = board
            board.winners = board.first.count > 1 && isComplete ? winners : nil
            return board
        }
    }
}
