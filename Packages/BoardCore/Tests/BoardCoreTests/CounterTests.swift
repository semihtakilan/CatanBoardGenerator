import XCTest
@testable import BoardCore

final class CounterTests: XCTestCase {
    // MARK: A hand

    func testNumbersAreAddedUp() {
        XCTAssertEqual(Flip7.Hand(numbers: [12, 7, 4]).points, 23)
        XCTAssertEqual(Flip7.Hand().points, 0)
        XCTAssertEqual(Flip7.Hand(numbers: [0]).points, 0)
    }

    func testDoubleCountsTheNumbersOnly() {
        // 12 + 7 = 19, doubled 38, then +6 and +2.
        XCTAssertEqual(Flip7.Hand(numbers: [12, 7], adders: [6, 2], doubled: true).points, 46)
        // The ×2 with no numbers doubles nothing.
        XCTAssertEqual(Flip7.Hand(adders: [10], doubled: true).points, 10)
    }

    func testSevenNumbersEarnTheBonusOnce() {
        let seven = Flip7.Hand(numbers: [0, 1, 2, 3, 4, 5, 6])
        XCTAssertTrue(seven.isFull)
        XCTAssertEqual(seven.points, 21 + 15)
        // The bonus is not doubled.
        XCTAssertEqual(Flip7.Hand(numbers: [0, 1, 2, 3, 4, 5, 6], adders: [4], doubled: true).points, 42 + 4 + 15)
        XCTAssertFalse(Flip7.Hand(numbers: [1, 2, 3, 4, 5, 6]).isFull)
    }

    func testBustScoresNothing() {
        XCTAssertEqual(Flip7.Hand(numbers: [12, 11], adders: [10], doubled: true, bust: true).points, 0)
        XCTAssertEqual(Flip7.Hand.busted.points, 0)
    }

    func testAHandHoldsEachCardOnceAndNoEighthNumber() {
        let hand = Flip7.Hand(numbers: [5, 5, 3, 99, -1], adders: [4, 4, 3])
        XCTAssertEqual(hand.numbers, [3, 5])
        XCTAssertEqual(hand.adders, [4])

        var full = Flip7.Hand(numbers: [0, 1, 2, 3, 4, 5, 6])
        XCTAssertFalse(full.canAdd(number: 7))
        full.toggle(number: 7)
        XCTAssertEqual(full.numbers.count, 7)
        full.toggle(number: 6)
        XCTAssertEqual(full.numbers, [0, 1, 2, 3, 4, 5])
        XCTAssertTrue(full.canAdd(number: 7))
    }

    func testPickingACardTakesBackABust() {
        var hand = Flip7.Hand.busted
        hand.toggle(number: 9)
        XCTAssertFalse(hand.bust)
        XCTAssertEqual(hand.points, 9)

        hand.bust = true
        hand.toggle(adder: 2)
        XCTAssertFalse(hand.bust)
        hand.bust = true
        hand.toggleDoubled()
        XCTAssertFalse(hand.bust)
        XCTAssertEqual(hand.points, 20)
    }

    // MARK: A game

    private func game(_ rounds: [[Int]]) -> Flip7.Game {
        var game = Flip7.Game(players: ["North", "South", "East"])
        for round in rounds {
            for (index, points) in round.enumerated() {
                game.set(hand(worth: points), for: index)
            }
            game.closeRound()
        }
        return game
    }

    /// A hand worth exactly these points, out of up to six number cards and the
    /// modifier cards: never a full hand, so no bonus comes into it.
    private func hand(worth points: Int) -> Flip7.Hand {
        if points == 0 { return .busted }
        func numbers(summing target: Int, below top: Int, left: Int) -> [Int]? {
            if target == 0 { return [] }
            guard left > 0, top >= 1 else { return nil }
            for number in stride(from: min(top, target), through: 1, by: -1) {
                if let rest = numbers(summing: target - number, below: number - 1, left: left - 1) { return [number] + rest }
            }
            return nil
        }
        for mask in 0..<(1 << Flip7.adders.count) {
            let adders = Flip7.adders.indices.filter { mask & (1 << $0) != 0 }.map { Flip7.adders[$0] }
            let rest = points - adders.reduce(0, +)
            if rest >= 0, let picked = numbers(summing: rest, below: 12, left: 6) {
                return Flip7.Hand(numbers: picked, adders: adders)
            }
        }
        preconditionFailure("no hand is worth \(points)")
    }

    func testARoundClosesWithoutEveryHand() {
        var game = Flip7.Game(players: ["North", "South", "East"])
        XCTAssertEqual(game.roundNumber, 1)
        XCTAssertTrue(game.roundIsEmpty)

        // One hand is enough: those left without one score nothing.
        game.set(Flip7.Hand(numbers: [10]), for: 0)
        XCTAssertFalse(game.roundIsEmpty)
        XCTAssertFalse(game.roundIsComplete)
        game.closeRound()
        XCTAssertEqual(game.rounds.count, 1)
        XCTAssertEqual(game.totals, [10, 0, 0])
        XCTAssertEqual(game.roundNumber, 2)
        XCTAssertTrue(game.roundIsEmpty, "the next round starts empty")

        // Everybody bust: a round with no hand at all closes too, with no points for anyone.
        game.closeRound()
        XCTAssertEqual(game.rounds.count, 2)
        XCTAssertEqual(game.totals, [10, 0, 0])
        game.reopenRound()
        XCTAssertEqual(game.current.map { $0?.points }, [0, 0, 0])
        game.set(nil, for: 0)
        game.set(nil, for: 1)
        game.set(nil, for: 2)

        // Entering every hand works as before.
        game.set(Flip7.Hand(numbers: [4]), for: 0)
        game.set(.busted, for: 1)
        game.set(Flip7.Hand(numbers: [7]), for: 2)
        XCTAssertTrue(game.roundIsComplete)
        game.closeRound()
        XCTAssertEqual(game.totals, [14, 0, 7])

        // A round taken back shows the hands that were filled in for those left out.
        game.reopenRound()
        game.reopenRound()
        XCTAssertEqual(game.current.map { $0?.points }, [10, 0, 0])
    }

    func testTheGameEndsWhenSomeoneReachesTheTarget() {
        var game = self.game([[60, 50, 40], [60, 50, 40], [60, 50, 40]])
        XCTAssertEqual(game.totals, [180, 150, 120])
        XCTAssertFalse(game.isOver)
        XCTAssertNil(game.winner)

        game.set(hand(worth: 20), for: 0)
        game.set(hand(worth: 45), for: 1)
        game.set(.busted, for: 2)
        game.closeRound()
        XCTAssertEqual(game.totals, [200, 195, 120])
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.winner, "North")
    }

    func testTheHighestTotalWinsNotTheFirstToTheTarget() {
        let game = self.game([[70, 70, 0], [70, 70, 0], [60, 65, 0]])
        XCTAssertEqual(game.totals, [200, 205, 0])
        XCTAssertEqual(game.winner, "South")
    }

    func testASharedLeadPlaysOn() {
        var game = self.game([[70, 70, 10], [70, 70, 10], [60, 60, 10]])
        XCTAssertEqual(game.totals, [200, 200, 30])
        XCTAssertFalse(game.isOver, "two players lead: another round")
        XCTAssertEqual(game.leaders, ["North", "South"])

        game.set(hand(worth: 5), for: 0)
        game.set(.busted, for: 1)
        game.set(.busted, for: 2)
        game.closeRound()
        XCTAssertEqual(game.winner, "North")
    }

    func testAFinishedGameTakesNoMoreHands() {
        var game = self.game([[70, 0, 0], [70, 0, 0], [60, 0, 0]])
        XCTAssertTrue(game.isOver)
        game.set(Flip7.Hand(numbers: [12]), for: 1)
        XCTAssertNil(game.current[1])
    }

    func testReopeningBringsTheLastRoundBack() {
        var game = self.game([[30, 20, 10], [5, 0, 12]])
        game.reopenRound()
        XCTAssertEqual(game.rounds.count, 1)
        XCTAssertEqual(game.totals, [30, 20, 10])
        XCTAssertEqual(game.current.map { $0?.points }, [5, 0, 12])
        XCTAssertTrue(game.roundIsComplete)

        // A game that was over is open again.
        var over = self.game([[70, 0, 0], [70, 0, 0], [60, 0, 0]])
        over.reopenRound()
        XCTAssertFalse(over.isOver)
    }

    // MARK: The scoreboard a memory keeps

    func testScoreboardKeepsPointsPerRound() {
        let board = game([[30, 20, 10], [5, 0, 12]]).scoreboard
        XCTAssertEqual(board.players, ["North", "South", "East"])
        XCTAssertEqual(board.rounds, [[30, 20, 10], [5, 0, 12]])
        XCTAssertEqual(board.totals, [35, 20, 22])
    }

    func testPlacesRankByTotalAndShareOnLevelPoints() {
        let board = Scoreboard(players: ["North", "South", "East", "West"], rounds: [[10, 30, 10, 5], [10, 5, 10, 0]])
        let places = board.places
        XCTAssertEqual(places.map(\.name), ["South", "North", "East", "West"])
        XCTAssertEqual(places.map(\.total), [35, 20, 20, 5])
        XCTAssertEqual(places.map(\.rank), [1, 2, 2, 4])
    }

    func testScoreboardFollowsARename() {
        var board = Scoreboard(players: ["North", "South"], rounds: [[1, 2]])
        board.rename("South", to: "Sun")
        XCTAssertEqual(board.players, ["North", "Sun"])
        XCTAssertEqual(board.totals, [1, 2])
    }

    func testScoreboardSurvivesBeingSaved() throws {
        let board = Scoreboard(players: ["North", "South"], rounds: [[12, 0], [36, 21]])
        let data = try JSONEncoder().encode(board)
        XCTAssertEqual(try JSONDecoder().decode(Scoreboard.self, from: data), board)

        let game = self.game([[30, 20, 10]])
        let saved = try JSONEncoder().encode(game)
        XCTAssertEqual(try JSONDecoder().decode(Flip7.Game.self, from: saved), game)
    }
}
