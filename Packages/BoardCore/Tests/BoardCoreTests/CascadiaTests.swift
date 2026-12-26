import XCTest
@testable import BoardCore

final class CascadiaTests: XCTestCase {
    private typealias Rule = Cascadia.Rule

    private func points(_ animal: Cascadia.Animal, _ card: Cascadia.Card, _ counts: Int...) -> Int {
        XCTAssertEqual(Cascadia.rule(animal, card).counts, counts.count, "\(animal) \(card)")
        return Cascadia.rule(animal, card).points(counts)
    }

    func testBears() {
        XCTAssertEqual((0...6).map { points(.bear, .a, $0) }, [0, 4, 11, 19, 27, 27, 27])
        XCTAssertEqual(points(.bear, .b, 2), 20)
        XCTAssertEqual(points(.bear, .c, 2, 1, 0), 9)
        XCTAssertEqual(points(.bear, .c, 1, 1, 1), 18, "one of each size earns three more")
        XCTAssertEqual(points(.bear, .c, 2, 1, 1), 20, "but only once")
        XCTAssertEqual(points(.bear, .d, 1, 1, 1), 26)
    }

    func testElk() {
        XCTAssertEqual(points(.elk, .a, 1, 1, 1, 1), 29)
        XCTAssertEqual(points(.elk, .b, 0, 0, 0, 2), 26)
        XCTAssertEqual(points(.elk, .c, 0, 0, 0, 0, 0, 0, 0, 1), 28)
        XCTAssertEqual(points(.elk, .c, 1, 1, 1, 1, 1, 1, 1, 0), 78)
        XCTAssertEqual(points(.elk, .d, 1, 1, 1, 1, 1, 1), 64)
    }

    func testSalmon() {
        XCTAssertEqual(points(.salmon, .a, 1, 1, 1, 1, 1, 1, 1), 88)
        XCTAssertEqual(points(.salmon, .b, 1, 1, 1, 1, 1), 43)
        XCTAssertEqual(points(.salmon, .c, 1, 1, 1), 37)
        XCTAssertEqual(points(.salmon, .d, 11), 11)
    }

    func testHawks() {
        XCTAssertEqual((0...9).map { points(.hawk, .a, $0) }, [0, 2, 5, 8, 11, 14, 18, 22, 26, 26])
        XCTAssertEqual((0...9).map { points(.hawk, .b, $0) }, [0, 0, 5, 9, 12, 16, 20, 24, 28, 28])
        XCTAssertEqual(points(.hawk, .c, 4), 12)
        XCTAssertEqual(points(.hawk, .d, 1, 1, 1), 20)
    }

    func testFoxes() {
        XCTAssertEqual(points(.fox, .a, 0, 0, 1, 0, 2), 13)
        XCTAssertEqual(points(.fox, .b, 1, 1, 1), 15)
        XCTAssertEqual(points(.fox, .c, 0, 0, 0, 0, 0, 1), 6)
        XCTAssertEqual(points(.fox, .d, 1, 1, 1, 1), 32)
    }

    func testTheSharedCards() {
        for animal in Cascadia.Animal.allCases {
            XCTAssertEqual(points(animal, .family, 1, 1, 1), 16)
            XCTAssertEqual(points(animal, .intermediate, 1, 1, 1), 25)
        }
        XCTAssertEqual(Cascadia.Cards(.family).shared, .family)
        XCTAssertNil(Cascadia.Cards(.family).letters)
        var cards = Cascadia.Cards()
        cards[.hawk] = .c
        XCTAssertEqual(cards.letters, "A A A C A")
        XCTAssertNil(cards.shared)
    }

    func testTheLargestHabitat() {
        XCTAssertEqual(Cascadia.largest([5, 3]), [2, 0])
        XCTAssertEqual(Cascadia.largest([4, 4]), [1, 1])
        XCTAssertEqual(Cascadia.largest([5, 3, 4]), [3, 0, 1])
        XCTAssertEqual(Cascadia.largest([5, 4, 4, 1]), [3, 0, 0, 0], "level in the second place")
        XCTAssertEqual(Cascadia.largest([5, 5, 4]), [2, 2, 0], "nothing for the second")
        XCTAssertEqual(Cascadia.largest([5, 5, 5, 4]), [1, 1, 1, 0])
        XCTAssertEqual(Cascadia.largest([5, 5, 5, 5]), [1, 1, 1, 1])
        XCTAssertEqual(Cascadia.largest([0, 0, 0]), [0, 0, 0])
    }

    private func game(tokens: [Int], bears: [Int], comparing: Bool = true) -> Cascadia.Game {
        var game = Cascadia.Game(players: ["Ada", "Bora", "Cem"], cards: Cascadia.Cards(), comparing: comparing)
        for seat in 0..<3 {
            var sheet = Cascadia.Sheet(cards: game.cards)
            sheet[.bear] = [bears[seat]]
            sheet[.forests] = 5 - seat
            sheet.tokens = tokens[seat]
            game.set(sheet, for: seat)
        }
        return game
    }

    func testTheTotalAddsEveryLine() {
        let game = game(tokens: [1, 0, 2], bears: [1, 2, 0])
        XCTAssertEqual(game.bonuses, [3, 1, 0])
        XCTAssertEqual(game.totals, [4 + 5 + 3 + 1, 11 + 4 + 1, 3 + 2])
        XCTAssertEqual(game.winners, ["Bora"])
        XCTAssertNil(game.scoreboard.winners)
        XCTAssertEqual(game.scoreboard.rows, ["bear", "elk", "salmon", "hawk", "fox", "habitats", "largest", "tokens"])
        XCTAssertEqual(game.scoreboard.totals, game.totals)
    }

    func testTheBonusCanBeLeftOut() {
        let game = game(tokens: [0, 0, 0], bears: [0, 0, 0], comparing: false)
        XCTAssertEqual(game.totals, [5, 4, 3])
        XCTAssertFalse(game.scoreboard.rows!.contains("largest"))
    }

    func testTheBonusWaitsForEverySheet() {
        var game = game(tokens: [0, 0, 0], bears: [0, 0, 0])
        game.set(nil, for: 2)
        XCTAssertEqual(game.bonuses, [0, 0, 0])
        XCTAssertEqual(game.winners, [])
        game.close()
        XCTAssertFalse(game.closed)
    }

    func testTokensPartLevelPlayers() {
        // 5 + 0 and 4 + 1: level, and Bora has the token.
        var game = game(tokens: [0, 1, 0], bears: [0, 0, 0], comparing: false)
        XCTAssertEqual(game.totals, [5, 5, 3])
        XCTAssertEqual(game.winners, ["Bora"])
        XCTAssertTrue(game.tokensDecided)
        XCTAssertEqual(game.scoreboard.winners, ["Bora"], "the totals alone would crown both")
        // Level on tokens too: they share the win.
        var sheet = game.sheets[0]!
        sheet[.forests] = 4
        sheet.tokens = 1
        game.set(sheet, for: 0)
        XCTAssertEqual(game.winners, ["Ada", "Bora"])
        XCTAssertFalse(game.tokensDecided)
    }

    func testAGameIsKeptWhole() throws {
        let game = game(tokens: [1, 2, 3], bears: [1, 1, 1])
        XCTAssertEqual(try JSONDecoder().decode(Cascadia.Game.self, from: JSONEncoder().encode(game)), game)
    }
}
