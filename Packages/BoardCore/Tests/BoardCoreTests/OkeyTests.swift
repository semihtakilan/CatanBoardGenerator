import XCTest
@testable import BoardCore

final class OkeyTests: XCTestCase {
    private let four = ["Ada", "Bora", "Cem", "Deniz"]

    func testAFinishTakesPointsOffTheOthers() {
        let game = Okey.Game(players: four, partners: false)
        XCTAssertEqual(game.points(of: .init(finisher: 1)), [-2, 0, -2, -2])
        XCTAssertEqual(game.points(of: .init(finisher: 0, finish: .okey)), [0, -4, -4, -4])
        XCTAssertEqual(game.points(of: .init(finisher: 0, finish: .pairs)), [0, -4, -4, -4])
        XCTAssertEqual(game.points(of: .init(finisher: 0, finish: .pairsOkey)), [0, -8, -8, -8])
    }

    func testShowingTheTileCostsTheOthersOne() {
        let game = Okey.Game(players: four, partners: false)
        XCTAssertEqual(game.points(of: .init(shower: 2)), [-1, -1, 0, -1], "nobody finished")
        XCTAssertEqual(game.points(of: .init(finisher: 0, shower: 1)), [-1, -2, -3, -3])
    }

    func testPartnersStayLevel() {
        var game = Okey.Game(players: four, partners: true)
        XCTAssertEqual(game.points(of: .init(finisher: 1, shower: 0)), [-2, -1, -2, -1])
        for _ in 0..<5 { game.add(.init(finisher: 2, finish: .okey)) }
        XCTAssertEqual(game.totals, [20, 0, 20, 0])
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.winners, ["Ada", "Cem"])
        XCTAssertEqual(game.scoreboard.winners, ["Ada", "Cem"])
    }

    func testTheGameEndsWhenSomebodyHasNothingLeft() {
        var game = Okey.Game(players: four, partners: false)
        for _ in 0..<9 { game.add(.init(finisher: 3)) }
        XCTAssertEqual(game.totals, [2, 2, 2, 20])
        XCTAssertFalse(game.isOver)
        XCTAssertEqual(game.winners, [])
        game.add(.init(finisher: 3))
        XCTAssertEqual(game.winners, ["Deniz"])
        XCTAssertNil(game.scoreboard.winners, "a single winner is the memory's own")
        game.add(.init(finisher: 0))
        XCTAssertEqual(game.hands.count, 10, "nothing is added to a finished game")
        game.undo()
        XCTAssertFalse(game.isOver)
        XCTAssertEqual(game.hands.count, 9)
    }

    func testAGameCanBeStoppedAndGoneOnWith() {
        var game = Okey.Game(players: four, partners: false)
        game.stop()
        XCTAssertFalse(game.isOver, "nothing was played")
        game.add(.init(finisher: 0)); game.add(.init(finisher: 1))
        game.stop()
        XCTAssertEqual(game.winners, ["Ada", "Bora"])
        game.undo()
        XCTAssertFalse(game.isOver)
        XCTAssertEqual(game.hands.count, 2)
    }
}

final class Okey101Tests: XCTestCase {
    private let four = ["Ada", "Bora", "Cem", "Deniz"]
    private typealias Rest = Okey101.Rest

    /// Ada finished, Bora has 30 left, Cem opened with pairs and has 20, Deniz never opened.
    private let rests: [Rest] = [Rest(), Rest(opening: .runs, tiles: 30), Rest(opening: .pairs, tiles: 20), Rest()]

    private func points(_ finish: Okey101.Finish, doubling: Bool = true) -> [Int] {
        Okey101.Game(players: four, partners: false, doubling: doubling).points(of: .init(finisher: 0, finish: finish, rests: rests))
    }

    func testAnOrdinaryFinish() {
        XCTAssertEqual(points(.normal), [-101, 30, 40, 202])
    }

    func testSpecialFinishesDoubleTheHand() {
        XCTAssertEqual(points(.okey), [-202, 60, 80, 404])
        XCTAssertEqual(points(.pairs), [-202, 60, 80, 404])
        XCTAssertEqual(points(.pairsOkey), [-404, 120, 160, 808])
        XCTAssertEqual(points(.pairsOkey, doubling: false), [-101, 30, 40, 202])
    }

    func testStraightFromTheHandNobodyHadOpened() {
        XCTAssertEqual(points(.straight), [-202, 404, 404, 404])
        XCTAssertEqual(points(.straightOkey), [-404, 808, 808, 808])
    }

    func testAnOkeyLeftIsNeverDoubled() {
        let game = Okey101.Game(players: four, partners: false)
        let left = [Rest(), Rest(opening: .runs, tiles: 5, okeys: 1), Rest(opening: .pairs, tiles: 5, okeys: 2), Rest()]
        XCTAssertEqual(game.points(of: .init(finisher: 0, finish: .okey, rests: left)), [-202, 111, 222, 404])
    }

    func testMistakesAndPointsWrittenByHand() {
        var game = Okey101.Game(players: four, partners: false)
        game.addMistake(1, for: 0); game.addMistake(1, for: 1); game.addMistake(1, for: 1)
        game.addMistake(-1, for: 3)
        XCTAssertEqual(game.mistakes, [1, 2, 0, 0])
        var left = rests
        left[3].written = 150
        game.close(finisher: 0, finish: .normal, rests: left)
        XCTAssertEqual(game.totals, [0, 232, 40, 150])
        XCTAssertEqual(game.mistakes, [0, 0, 0, 0])
    }

    func testTheTilesRanOut() {
        let game = Okey101.Game(players: four, partners: false)
        XCTAssertEqual(game.points(of: .init(finisher: nil, rests: rests)), [202, 30, 40, 202])
        XCTAssertEqual(game.points(of: .init(finisher: nil, rests: [Rest(), Rest(), Rest(), Rest()], mistakes: [0, 1, 0, 0])), [0, 101, 0, 0])
    }

    func testPartnersAddUp() {
        var game = Okey101.Game(players: four, partners: true, length: 1)
        XCTAssertEqual(game.points(of: .init(finisher: 0, rests: rests)), [-101, 30, 0, 202], "the partner writes nothing")
        game.close(finisher: 0, finish: .normal, rests: rests)
        XCTAssertEqual(game.totals, [-101, 232, -101, 232])
        XCTAssertEqual(game.winners, ["Ada", "Cem"])
    }

    func testTheLowestTotalWinsAfterTheAgreedHands() {
        var game = Okey101.Game(players: ["Ada", "Bora"], partners: true, length: 2)
        XCTAssertFalse(game.partners, "partners need four")
        game.close(finisher: 0, finish: .normal, rests: [Rest(), Rest()])
        XCTAssertFalse(game.isOver)
        game.close(finisher: 1, finish: .okey, rests: [Rest(opening: .runs, tiles: 10), Rest()])
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.totals, [-81, 0])
        XCTAssertEqual(game.winners, ["Ada"])
        XCTAssertEqual(game.scoreboard.places.map(\.name), ["Ada", "Bora"])
    }

    func testTakingAHandBackKeepsItsMistakes() {
        var game = Okey101.Game(players: ["Ada", "Bora"], partners: false)
        game.addMistake(1, for: 1)
        game.close(finisher: 0, finish: .pairs, rests: [Rest(), Rest()])
        game.addMistake(1, for: 0)
        game.undo()
        XCTAssertEqual(game.mistakes, [1, 1])
        XCTAssertTrue(game.hands.isEmpty)
    }

    func testCorrectingTheLastHand() {
        var game = Okey101.Game(players: ["Ada", "Bora"], partners: false, length: 1)
        game.addMistake(1, for: 1)
        game.close(finisher: 0, finish: .normal, rests: [Rest(), Rest()])
        XCTAssertEqual(game.totals, [-101, 303])
        game.correct(finisher: 1, finish: .normal, rests: [Rest(), Rest()])
        XCTAssertEqual(game.totals, [202, 0])
        XCTAssertEqual(game.winners, ["Bora"])
    }

    func testAGameIsKeptWhole() throws {
        var game = Okey101.Game(players: four, partners: true, length: 7, doubling: false)
        game.close(finisher: 0, finish: .normal, rests: rests)
        game.addMistake(1, for: 2)
        XCTAssertEqual(try JSONDecoder().decode(Okey101.Game.self, from: JSONEncoder().encode(game)), game)
    }
}
