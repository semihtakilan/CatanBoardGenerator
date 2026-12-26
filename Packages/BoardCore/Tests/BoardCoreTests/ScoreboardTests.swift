import XCTest
@testable import BoardCore

final class ScoreboardTests: XCTestCase {
    func testScoresKeptByEarlierVersionsStillOpen() throws {
        let kept = Data(#"{"players":["Ada","Bora"],"rounds":[[10,20],[5,1]]}"#.utf8)
        let scores = try JSONDecoder().decode(Scoreboard.self, from: kept)
        XCTAssertEqual(scores, Scoreboard(players: ["Ada", "Bora"], rounds: [[10, 20], [5, 1]]))
        XCTAssertEqual(scores.places.map(\.name), ["Bora", "Ada"])
        let rows = Data(#"{"players":["Ada"],"rounds":[[7]],"rows":["trees"]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Scoreboard.self, from: rows).rows, ["trees"])
    }

    /// The versions already on the phones of a party must be able to read what this one shares.
    func testAnOrdinaryGameIsKeptAsBefore() throws {
        let data = try JSONEncoder().encode(Scoreboard(players: ["Ada"], rounds: [[1]]))
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys
        XCTAssertEqual(Set(keys), ["players", "rounds"])
    }

    func testTheLowestTotalCanWin() {
        let scores = Scoreboard(players: ["Ada", "Bora", "Cem"], rounds: [[202, -101, 202]], lowestWins: true)
        XCTAssertEqual(scores.places.map(\.name), ["Bora", "Ada", "Cem"])
        XCTAssertEqual(scores.places.map(\.rank), [1, 2, 2])
    }

    func testPointsCanStartAboveNothing() {
        let scores = Scoreboard(players: ["Ada", "Bora"], rounds: [[0, -2], [-4, 0]], start: 20)
        XCTAssertEqual(scores.totals, [16, 18])
    }

    func testARenamedPlayerKeepsTheirWin() {
        var scores = Scoreboard(players: ["Ada", "Bora"], rounds: [], winners: ["Ada", "Bora"])
        scores.rename("Ada", to: "Ece")
        XCTAssertEqual(scores.winners, ["Ece", "Bora"])
        XCTAssertEqual(scores.players, ["Ece", "Bora"])
    }
}
