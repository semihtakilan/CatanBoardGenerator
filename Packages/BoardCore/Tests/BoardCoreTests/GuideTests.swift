import XCTest
@testable import BoardCore

/// The guides are words in files: these tests read every one of them, in every language, and
/// hold them to each other and to what the counter counts.
final class GuideTests: XCTestCase {
    /// The pictures the app has of Flip 7's cards, by the names a guide uses for them.
    private static let flip7Cards = Set(Flip7.numbers.map(String.init) + Flip7.adders.map { "Plus\($0)" } + ["Double", "Bust"])

    private func guide(_ game: String, _ language: String, file: StaticString = #filePath, line: UInt = #line) throws -> Guide {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "\(game).\(language)", withExtension: "json"),
                                "no guide for \(game) in \(language)", file: file, line: line)
        return try JSONDecoder().decode(Guide.self, from: Data(contentsOf: url))
    }

    func testEveryGuideIsWrittenInEveryLanguage() throws {
        for game in Guide.games {
            for language in Guide.languages {
                let guide = try guide(game, language)
                XCTAssertEqual(guide.game, game)
                XCTAssertFalse(guide.summary.isEmpty)
                XCTAssertEqual(guide.facts.map(\.kind), [.players, .time, .goal], "\(game).\(language)")
                XCTAssertTrue(guide.facts.allSatisfy { !$0.text.isEmpty })
                XCTAssertFalse(guide.sections.isEmpty)
                XCTAssertEqual(Set(guide.sections.map(\.id)).count, guide.sections.count, "a section id is used twice in \(game).\(language)")
                for section in guide.sections {
                    XCTAssertFalse(section.title.isEmpty)
                    XCTAssertFalse(section.blocks.isEmpty, "\(section.id) is empty in \(game).\(language)")
                    for (index, block) in section.blocks.enumerated() {
                        XCTAssertTrue(block.isWhole, "block \(index) of \(section.id) in \(game).\(language) lacks a part")
                    }
                }
            }
        }
    }

    /// A translation says the same things in the same order: the same sections, the same kinds
    /// of blocks, the same number of steps, the same cards.
    func testTheLanguagesSayTheSame() throws {
        for game in Guide.games {
            let english = try guide(game, "en")
            for language in Guide.languages where language != "en" {
                let other = try guide(game, language)
                XCTAssertEqual(other.sections.map(\.id), english.sections.map(\.id), "\(game).\(language)")
                for (theirs, ours) in zip(other.sections, english.sections) {
                    XCTAssertEqual(theirs.blocks.map(\.kind), ours.blocks.map(\.kind), "\(ours.id) in \(game).\(language)")
                    XCTAssertEqual(theirs.blocks.map { $0.items?.count }, ours.blocks.map { $0.items?.count }, "\(ours.id) in \(game).\(language)")
                    XCTAssertEqual(theirs.blocks.map(\.cards), ours.blocks.map(\.cards), "\(ours.id) in \(game).\(language)")
                }
            }
        }
    }

    func testLoadingFallsBackToEnglish() {
        XCTAssertNotNil(Guide.load(Flip7.id, language: "tr"))
        XCTAssertEqual(Guide.load(Flip7.id, language: "de"), Guide.load(Flip7.id, language: "en"))
        XCTAssertNotEqual(Guide.load(Flip7.id, language: "tr"), Guide.load(Flip7.id, language: "en"))
        XCTAssertNil(Guide.load("chess", language: "en"))
    }

    // MARK: Flip 7

    func testFlip7ShowsOnlyCardsTheAppHas() throws {
        for language in Guide.languages {
            let cards = try guide(Flip7.id, language).sections.flatMap(\.blocks).flatMap { $0.cards ?? [] }
            XCTAssertFalse(cards.isEmpty)
            XCTAssertTrue(Set(cards).isSubset(of: Self.flip7Cards), "unknown cards: \(Set(cards).subtracting(Self.flip7Cards))")
        }
    }

    /// An example hand comes to what the counter makes of the same cards.
    func testFlip7ExamplesAddUpAsTheCounterDoes() throws {
        for language in Guide.languages {
            let examples = try guide(Flip7.id, language).sections.flatMap(\.blocks).filter { $0.kind == .cards }
            var checked = 0
            for example in examples {
                let cards = example.cards ?? []
                let hand = Flip7.Hand(numbers: cards.compactMap(Int.init),
                                      adders: cards.filter { $0.hasPrefix("Plus") }.compactMap { Int($0.dropFirst(4)) },
                                      doubled: cards.contains("Double"))
                // Seven numbers in a row are a Flip 7, and a hand holds no number twice.
                XCTAssertEqual(hand.numbers.count, cards.compactMap(Int.init).count, "a number is shown twice")
                guard let sum = example.text?.components(separatedBy: "= ").last, example.text?.contains("= ") == true else { continue }
                XCTAssertEqual(Int(sum.filter(\.isNumber)), hand.points, "\(example.text ?? "") in \(language)")
                checked += 1
            }
            XCTAssertGreaterThan(checked, 0, "no worked example in \(language)")
        }
    }

    /// The numbers the guide names are the ones the counter plays to.
    func testFlip7NamesTheCountersNumbers() throws {
        for language in Guide.languages {
            let guide = try guide(Flip7.id, language)
            let scoring = try XCTUnwrap(guide.sections.first { $0.id == "scoring" })
            let words = scoring.blocks.flatMap { [$0.text ?? ""] + ($0.items ?? []) }.joined(separator: " ")
            XCTAssertTrue(words.contains("\(Flip7.target)"), language)
            XCTAssertTrue(words.contains("\(Flip7.sevenBonus)"), language)
            XCTAssertEqual(guide.facts.first { $0.kind == .goal }?.text.contains("\(Flip7.target)"), true, language)
        }
    }
}
