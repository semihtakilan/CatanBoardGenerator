import XCTest
@testable import BoardCore

final class HarmoniesTests: XCTestCase {
    private func sheet(_ change: (inout Harmonies.Sheet) -> Void) -> Harmonies.Sheet {
        var sheet = Harmonies.Sheet()
        change(&sheet)
        return sheet
    }

    func testTreesScoreByTheirHeight() {
        let sheet = sheet { $0.bushes = 2; $0.trees = 3; $0.tallTrees = 1 }
        XCTAssertEqual(sheet.points(.trees, side: .river), 2 * 1 + 3 * 3 + 1 * 7)
    }

    func testMountainsScoreByTheirHeight() {
        let sheet = sheet { $0.mountains = [1, 2, 3] }
        XCTAssertEqual(sheet.points(.mountains, side: .river), 1 * 1 + 2 * 3 + 3 * 7)
    }

    func testFieldsAndBuildingsScoreFiveEach() {
        let sheet = sheet { $0.fields = 3; $0.buildings = 2 }
        XCTAssertEqual(sheet.points(.fields, side: .river), 15)
        XCTAssertEqual(sheet.points(.buildings, side: .river), 10)
    }

    func testTheRiverScoresByItsLength() {
        XCTAssertEqual([0, 1, 2, 3, 4, 5, 6, 7, 8, 10].map(Harmonies.river), [0, 0, 2, 5, 8, 11, 15, 19, 23, 31])
    }

    func testWaterFollowsTheSideOfTheBoard() {
        let sheet = sheet { $0.water = 4 }
        XCTAssertEqual(sheet.points(.water, side: .river), 8, "a river of four tokens")
        XCTAssertEqual(sheet.points(.water, side: .islands), 20, "four islands")
    }

    func testCardsAreAddedUp() {
        let sheet = sheet { $0.cards = [9, 0, 16, 5] }
        XCTAssertEqual(sheet.points(.animals, side: .river), 30)
    }

    func testTheCardNumbersAreThoseOfTheAnimalCards() {
        let cards = Harmonies.animalCards
        XCTAssertEqual(cards.count, 32)
        for track in cards {
            XCTAssertTrue((2...5).contains(track.count), "a card holds two to five cubes: \(track)")
            XCTAssertEqual(track, track.sorted(), "a track climbs: \(track)")
            XCTAssertEqual(Set(track).count, track.count)
        }
        XCTAssertEqual(cards.map(\.count).reduce(0, +), 96)
        // What the finished cards are worth: twice 18 at the top, once 9 at the bottom.
        let finished = cards.compactMap(\.last)
        XCTAssertEqual(finished.filter { $0 == 18 }.count, 2)
        XCTAssertEqual(finished.min(), 9)
        XCTAssertEqual(finished.reduce(0, +), 467)
        // Sixteen different numbers are printed on the cards: 2 to 18, without 7.
        XCTAssertEqual(Harmonies.cardValues, Array(2...18).filter { $0 != 7 })
    }

    func testTheTotalAddsEveryLine() {
        let sheet = sheet {
            $0.bushes = 1; $0.trees = 2; $0.tallTrees = 2      // 1 + 6 + 14 = 21
            $0.mountains = [0, 2, 1]                           // 6 + 7 = 13
            $0.fields = 2                                      // 10
            $0.buildings = 1                                   // 5
            $0.water = 5                                       // 11
            $0.cards = [12, 7]                                 // 19
        }
        XCTAssertEqual(sheet.total(side: .river), 21 + 13 + 10 + 5 + 11 + 19)
        XCTAssertEqual(Harmonies.Sheet().total(side: .islands), 0)
    }

    func testTheResultWaitsForEverySheet() {
        var game = Harmonies.Game(players: ["North", "South"], side: .river)
        XCTAssertEqual(game.missing, 2)
        game.set(sheet { $0.fields = 2 }, for: 0)
        XCTAssertFalse(game.isComplete)
        XCTAssertNil(game.winner)
        game.close()
        XCTAssertFalse(game.closed, "a sheet is missing")

        game.set(sheet { $0.fields = 1 }, for: 1)
        XCTAssertTrue(game.isComplete)
        game.close()
        XCTAssertTrue(game.closed)
        XCTAssertEqual(game.totals, [10, 5])
        XCTAssertEqual(game.winner, "North")

        game.reopen()
        XCTAssertFalse(game.closed)
        XCTAssertEqual(game.totals, [10, 5], "the sheets are kept")
    }

    func testLevelPlayersArePartedByCubes() {
        var game = Harmonies.Game(players: ["North", "South", "East"], side: .islands)
        game.set(sheet { $0.fields = 4 }, for: 0)
        game.set(sheet { $0.water = 4 }, for: 1)
        game.set(sheet { $0.fields = 1 }, for: 2)
        XCTAssertEqual(game.leaders, [0, 1])
        XCTAssertEqual(game.level, [0, 1])
        XCTAssertNil(game.winner, "level on points, and no cubes counted yet")

        // The cubes of someone behind on points do not matter.
        game.setCubes(9, for: 2)
        XCTAssertNil(game.winner)
        game.setCubes(5, for: 0)
        game.setCubes(6, for: 1)
        XCTAssertEqual(game.level, [1])
        XCTAssertEqual(game.winner, "South")
    }

    func testAWinSharedOnCubesTooIsNamedByTheGroup() {
        var game = Harmonies.Game(players: ["North", "South", "East"], side: .river)
        game.set(sheet { $0.fields = 2 }, for: 0)
        game.set(sheet { $0.buildings = 2 }, for: 1)
        game.set(Harmonies.Sheet(), for: 2)
        game.setCubes(4, for: 0)
        game.setCubes(4, for: 1)
        XCTAssertNil(game.winner)
        game.name("East")
        XCTAssertNil(game.winner, "only one of those level can be named")
        game.name("South")
        XCTAssertEqual(game.winner, "South")

        // A corrected sheet or count asks again.
        game.setCubes(5, for: 0)
        XCTAssertEqual(game.winner, "North")
        game.setCubes(4, for: 0)
        XCTAssertNil(game.winner)
    }

    func testTheScoreboardKeepsThePointsLineByLine() {
        var game = Harmonies.Game(players: ["North", "South"], side: .river)
        game.set(sheet { $0.trees = 2; $0.water = 3; $0.cards = [8] }, for: 0)
        game.set(sheet { $0.mountains = [2, 0, 1]; $0.buildings = 1 }, for: 1)
        let board = game.scoreboard
        XCTAssertEqual(board.rows, ["trees", "mountains", "fields", "buildings", "water", "animals"])
        XCTAssertEqual(board.rounds, [[6, 0], [0, 9], [0, 0], [0, 5], [5, 0], [8, 0]])
        XCTAssertEqual(board.totals, [19, 14])
        XCTAssertEqual(board.places.map(\.name), ["North", "South"])

        // It survives being stored, and a board from a game played in rounds has no lines.
        let stored = try! JSONEncoder().encode(board)
        XCTAssertEqual(try! JSONDecoder().decode(Scoreboard.self, from: stored), board)
        let older = #"{"players":["A","B"],"rounds":[[1,2]]}"#.data(using: .utf8)!
        XCTAssertNil(try! JSONDecoder().decode(Scoreboard.self, from: older).rows)
    }

    func testARenamedPlayerKeepsTheirSheet() {
        var game = Harmonies.Game(players: ["North", "South"], side: .river)
        game.set(sheet { $0.fields = 1 }, for: 0)
        game.set(sheet { $0.fields = 1 }, for: 1)
        game.name("North")
        game.rename("North", to: "Polar")
        XCTAssertEqual(game.players, ["Polar", "South"])
        XCTAssertEqual(game.winner, "Polar")
    }
}
