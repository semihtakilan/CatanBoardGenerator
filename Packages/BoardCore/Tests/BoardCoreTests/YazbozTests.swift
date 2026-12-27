import XCTest
@testable import BoardCore

final class YazbozTests: XCTestCase {
    private let four = ["Ada", "Bora", "Cem", "Deniz"]
    private typealias Game = Yazboz.Game

    private func written(_ game: inout Game, _ numbers: [Int]) {
        for (column, number) in numbers.enumerated() { game.write(number, column: column) }
    }

    func testAFullLineMakesRoomForTheNext() {
        var game = Game(kind: .okey101, players: four, partners: false)
        written(&game, [-101, 30, 202])
        XCTAssertEqual(game.handNumber, 1)
        XCTAssertEqual(game.totals, [-101, 30, 202, 0], "the open line counts already")
        game.write(40, column: 3)
        XCTAssertEqual(game.handNumber, 2)
        XCTAssertEqual(game.open, [nil, nil, nil, nil])
        XCTAssertEqual(game.leading, [0])
    }

    func testAnyNumberIsPutRight() {
        var game = Game(kind: .okey101, players: four, partners: false)
        written(&game, [-101, 30, 202, 40])
        game.write(35, line: 0, column: 1)
        XCTAssertEqual(game.totals, [-101, 35, 202, 40])
        game.write(1, line: 7, column: 1)
        XCTAssertEqual(game.totals, [-101, 35, 202, 40])
    }

    func testAPenaltyIsNotAHand() {
        var game = Game(kind: .okey101, players: four, partners: false)
        game.write(30, column: 0)
        game.penalize(2)
        XCTAssertEqual(game.totals, [30, 0, 101, 0])
        XCTAssertEqual(game.handNumber, 1)
        XCTAssertEqual(game.open[0], 30, "the hand being written stays")
    }

    func testTheTableKeptHasOneLineForEachHand() {
        var game = Game(kind: .okey101, players: ["Ada", "Bora"], partners: false)
        game.penalize(0)
        XCTAssertEqual(game.scoreboard.rounds, [[101, 0]])
        written(&game, [-101, 30])
        game.penalize(1)
        written(&game, [40, -101])
        game.penalize(1)
        XCTAssertEqual(game.scoreboard.rounds, [[0, 30], [40, 101]])
        XCTAssertEqual(game.scoreboard.totals, game.totals)
    }

    func testOkeyTakesOneTap() {
        var game = Game(kind: .okey, players: four, partners: false)
        XCTAssertEqual(game.totals, [20, 20, 20, 20])
        game.take(2, for: 1)
        game.take(Yazboz.shown, for: 0, aside: true)
        XCTAssertEqual(game.totals, [18, 19, 17, 17])
        XCTAssertEqual(game.handNumber, 2)
        XCTAssertFalse(game.ranOut)
        game.take(8, for: 1); game.take(8, for: 1); game.take(8, for: 1)
        XCTAssertTrue(game.ranOut)
        XCTAssertFalse(game.isOver, "the table says when it ends")
    }

    func testPairsShareAColumn() {
        var game = Game(kind: .okey, players: four, partners: true)
        XCTAssertEqual(game.columns, 2)
        XCTAssertEqual(game.names(1), ["Bora", "Deniz"])
        game.take(4, for: 1)
        XCTAssertEqual(game.totals, [16, 20])
        game.finish()
        XCTAssertEqual(game.winners, ["Bora", "Deniz"])
        XCTAssertEqual(game.scoreboard.totals, [16, 20, 16, 20])
        XCTAssertEqual(game.scoreboard.winners, ["Bora", "Deniz"])
        XCTAssertFalse(Game(kind: .okey101, players: ["Ada", "Bora"], partners: true).partners)
    }

    func testTakingBackStepByStep() {
        var game = Game(kind: .okey101, players: ["Ada", "Bora"], partners: false)
        XCTAssertFalse(game.canUndo)
        written(&game, [-101, 30])
        game.penalize(0)
        game.undo()
        XCTAssertEqual(game.lines.count, 1, "the penalty")
        game.undo()
        XCTAssertEqual(game.open, [-101, nil], "the last number of the line, not all of it")
        game.undo()
        XCTAssertTrue(game.isEmpty)

        var okey = Game(kind: .okey, players: four, partners: false)
        okey.take(2, for: 0)
        okey.undo()
        XCTAssertTrue(okey.isEmpty, "one tap wrote it, one takes it back")
    }

    func testTheLowestTotalWins101() {
        var game = Game(kind: .okey101, players: four, partners: false)
        game.finish()
        XCTAssertFalse(game.isOver, "nothing is written")
        written(&game, [-101, 30, 202, 40])
        game.write(-202, column: 1)
        game.finish()
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.winners, ["Bora"], "a line left half way counts")
        XCTAssertEqual(game.scoreboard.places.first?.name, "Bora")
        game.write(5, line: 0, column: 0)
        XCTAssertEqual(game.totals[0], -101, "nothing is written after the end")
        game.undo()
        XCTAssertFalse(game.isOver)
    }

    func testLevelPlayersShareTheWin() {
        var game = Game(kind: .okey101, players: ["Ada", "Bora", "Cem"], partners: false)
        written(&game, [10, 10, 30])
        game.finish()
        XCTAssertEqual(game.winners, ["Ada", "Bora"])
    }

    func testAddingUpWhatIsTyped() {
        XCTAssertEqual(Yazboz.sum("30+202"), 232)
        XCTAssertEqual(Yazboz.sum("-101"), -101)
        XCTAssertEqual(Yazboz.sum("30-101"), -71)
        XCTAssertEqual(Yazboz.sum("30+"), 30)
        XCTAssertEqual(Yazboz.sum("0"), 0)
        XCTAssertNil(Yazboz.sum(""))
        XCTAssertNil(Yazboz.sum("-"))
    }

    func testThePadsAreKeptApartAndSaved() throws {
        var pads = Yazboz.Pads()
        pads[.okey] = Game(kind: .okey, players: four, partners: false)
        pads[.okey101] = Game(kind: .okey101, players: four, partners: true)
        pads[.okey101]?.write(12, column: 0)
        pads.rename("Ada", to: "Ayla")
        let back = try JSONDecoder().decode(Yazboz.Pads.self, from: JSONEncoder().encode(pads))
        XCTAssertEqual(back, pads)
        XCTAssertEqual(back[.okey]?.players.first, "Ayla")
        XCTAssertEqual(back[.okey101]?.open, [12, nil])
        pads[.okey] = nil
        XCTAssertNil(pads[.okey])
        XCTAssertNotNil(pads[.okey101])
    }
}
