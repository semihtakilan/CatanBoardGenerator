import Foundation

/// How a game is played, told in the app's own words: what it is about, how a turn goes, how
/// it is scored, and the rules a table most often gets wrong.
///
/// The words are not in the code. Each game has one file a language in `Guides`, named
/// `<game>.<language>.json`; a game gets its guide by getting its files. Nothing in them is
/// taken from a rulebook's text or pictures: the rules are retold, and the box has the last word.
public struct Guide: Codable, Hashable, Sendable {
    /// The game's id, as its tool and its memories know it.
    public var game: String
    /// What the game is, in a sentence or two.
    public var summary: String
    /// At a glance: how many play, how long, what ends it.
    public var facts: [Fact]
    public var sections: [Section]

    public struct Fact: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case players, time, goal
        }

        public var kind: Kind
        public var text: String
    }

    public struct Section: Codable, Hashable, Identifiable, Sendable {
        /// The same in every language: "setup", "turn", "scoring", "mistakes".
        public var id: String
        public var title: String
        public var blocks: [Block]
    }

    /// One piece of a section. Which of its parts it needs depends on its kind.
    public struct Block: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable {
            /// A paragraph: `text`.
            case text
            /// What to do, in order: `items`.
            case steps
            /// Things side by side, in no order: `items`.
            case points
            /// The game's own cards as an example: `cards`, and `text` under them.
            case cards
            /// A card or a word of the game and what it does: `title`, `text`, and
            /// `cards` if it has a picture.
            case term
            /// A rule often played wrong: `title` is the doubt, `text` is the rule.
            case mistake
        }

        public var kind: Kind
        public var title: String?
        public var text: String?
        public var items: [String]?
        /// Names of the game's card pictures, as the app's pictures are named.
        public var cards: [String]?

        public init(kind: Kind, title: String? = nil, text: String? = nil, items: [String]? = nil, cards: [String]? = nil) {
            self.kind = kind
            self.title = title
            self.text = text
            self.items = items
            self.cards = cards
        }

        /// Whether the block has everything its kind shows.
        public var isWhole: Bool {
            func written(_ words: String?) -> Bool { !(words ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            switch kind {
            case .text: return written(text)
            case .steps, .points: return !(items ?? []).isEmpty && (items ?? []).allSatisfy(written)
            case .cards: return !(cards ?? []).isEmpty && written(text)
            case .term, .mistake: return written(title) && written(text)
            }
        }
    }

    // MARK: The files

    /// The languages the guides are written in. English is the one every guide has.
    public static let languages = ["en", "tr"]

    /// The games with a guide.
    public static let games = [Flip7.id]

    /// The game's guide in this language, or in English where it is not written in it.
    public static func load(_ game: String, language: String) -> Guide? {
        read(game, language) ?? (language == "en" ? nil : read(game, "en"))
    }

    private static func read(_ game: String, _ language: String) -> Guide? {
        guard games.contains(game),
              let url = Bundle.module.url(forResource: "\(game).\(language)", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Guide.self, from: data)
    }
}
