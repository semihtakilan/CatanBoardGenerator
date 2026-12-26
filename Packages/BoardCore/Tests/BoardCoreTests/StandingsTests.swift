import XCTest
@testable import BoardCore

final class StandingsTests: XCTestCase {
    private let roster = ["Ada", "Bora", "Cem"]

    private func record(_ name: String, in records: [PlayerRecord]) -> PlayerRecord {
        records.first { $0.name == name }!
    }

    func testNoGamesGivesEmptyRecords() {
        let records = Standings.records(roster: roster, games: [])
        XCTAssertEqual(records.map(\.name), roster)
        XCTAssertTrue(records.allSatisfy { $0.games == 0 && $0.wins == 0 && $0.winRate == nil && $0.lastWin == nil })
        XCTAssertTrue(Standings.leaders(records).isEmpty)
    }

    func testGamesWinsAndRate() {
        let games = [
            GameResult(winner: "Ada", players: roster),
            GameResult(winner: "Bora", players: ["Ada", "Bora"]),
            GameResult(winner: "Ada", players: roster),
            GameResult(winner: "Ada", players: ["Ada", "Cem"]),
        ]
        let records = Standings.records(roster: roster, games: games)
        let ada = record("Ada", in: records)
        XCTAssertEqual(ada.games, 4)
        XCTAssertEqual(ada.wins, 3)
        XCTAssertEqual(ada.winRate, 0.75)
        XCTAssertEqual(ada.lastWin, 3)
        let bora = record("Bora", in: records)
        XCTAssertEqual(bora.games, 3)
        XCTAssertEqual(bora.wins, 1)
        XCTAssertEqual(bora.lastWin, 1)
        let cem = record("Cem", in: records)
        XCTAssertEqual(cem.games, 3)
        XCTAssertEqual(cem.wins, 0)
        XCTAssertEqual(cem.winRate, 0)
        XCTAssertNil(cem.lastWin)
    }

    func testStreaksCountOnlyGamesPlayed() {
        let games = [
            GameResult(winner: "Ada", players: roster),
            GameResult(winner: "Ada", players: roster),
            // Ada sat this one out, which does not break the run.
            GameResult(winner: "Bora", players: ["Bora", "Cem"]),
            GameResult(winner: "Ada", players: roster),
            GameResult(winner: "Cem", players: roster),
            GameResult(winner: "Ada", players: roster),
        ]
        let records = Standings.records(roster: roster, games: games)
        let ada = record("Ada", in: records)
        XCTAssertEqual(ada.bestStreak, 3)
        XCTAssertEqual(ada.streak, 1)
        let bora = record("Bora", in: records)
        XCTAssertEqual(bora.bestStreak, 1)
        XCTAssertEqual(bora.streak, 0)
    }

    func testAGameWithOnlyItsWinnerCountsForTheWinner() {
        let game = GameResult(winner: "Bora")
        XCTAssertEqual(game.players, ["Bora"])
        let records = Standings.records(roster: roster, games: [game, GameResult(winner: "Ada", players: ["Bora"])])
        XCTAssertEqual(record("Bora", in: records).games, 2)
        XCTAssertEqual(record("Bora", in: records).wins, 1)
        XCTAssertEqual(record("Ada", in: records).games, 1, "the winner is at the table even if not listed")
    }

    func testNamesOffTheRosterAndRepeatsAreIgnored() {
        let games = [GameResult(winner: "Deniz", players: ["Deniz", "Ada", "Ada"])]
        let records = Standings.records(roster: roster, games: games)
        XCTAssertEqual(records.count, 3)
        XCTAssertEqual(record("Ada", in: records).games, 1)
        XCTAssertEqual(record("Ada", in: records).wins, 0)
    }

    func testRankingAndLeaders() {
        var a = PlayerRecord(name: "A"); a.games = 4; a.wins = 2
        var b = PlayerRecord(name: "B"); b.games = 2; b.wins = 2
        var c = PlayerRecord(name: "C"); c.games = 5; c.wins = 1
        var d = PlayerRecord(name: "D"); d.games = 3; d.wins = 0
        let e = PlayerRecord(name: "E")
        var f = PlayerRecord(name: "F"); f.games = 3; f.wins = 0
        let ranked = Standings.ranked([a, b, c, d, e, f])
        // Same wins: the better rate first. No wins: those who played before those who did
        // not, and the order given between equals.
        XCTAssertEqual(ranked.map(\.name), ["B", "A", "C", "D", "F", "E"])
        XCTAssertEqual(Standings.leaders(ranked), ["A", "B"])
    }

    func testEqualsShareAPlace() {
        func record(_ name: String, _ games: Int, _ wins: Int) -> PlayerRecord {
            var record = PlayerRecord(name: name); record.games = games; record.wins = wins; return record
        }
        func ranks(_ records: [PlayerRecord]) -> [Int?] { Standings.places(records).map(\.rank) }
        XCTAssertEqual(ranks([record("A", 4, 2), record("B", 4, 2), record("C", 4, 0), record("D", 0, 0)]), [1, 1, 3, nil])
        XCTAssertEqual(ranks([record("A", 4, 2), record("B", 4, 1), record("C", 4, 1), record("D", 4, 0)]), [1, 2, 2, 4])
        XCTAssertEqual(ranks([record("A", 3, 1), record("B", 3, 1), record("C", 3, 1)]), [1, 1, 1])
        // The same wins out of fewer games are not the same.
        XCTAssertEqual(ranks([record("A", 4, 2), record("B", 2, 2)]), [1, 2])
        XCTAssertEqual(ranks([record("A", 0, 0), record("B", 0, 0)]), [nil, nil])
    }

    func testASharedWinCountsForEachWhoWon() {
        let games = [GameResult(winners: ["Ada", "Cem"], players: roster), GameResult(winner: "Cem", players: roster)]
        let records = Standings.records(roster: roster, games: games)
        XCTAssertEqual(records.map(\.wins), [1, 0, 2])
        XCTAssertEqual(records.map(\.games), [2, 2, 2])
        XCTAssertEqual(record("Cem", in: records).bestStreak, 2)
        XCTAssertEqual(GameResult(winners: ["Ada", "Bora"], players: ["Ada"]).players, ["Ada", "Bora"])
    }
}
