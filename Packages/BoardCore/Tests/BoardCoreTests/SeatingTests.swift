import XCTest
@testable import BoardCore

final class SeatingTests: XCTestCase {
    private let ada = PartyRules.Entry(id: "a", name: "Ada")
    private let bora = PartyRules.Entry(id: "b", name: "Bora")
    private let cem = PartyRules.Entry(id: "c", name: "Cem")
    private var seating: Seating { Seating(roster: [ada, bora, cem]) }

    // MARK: Keeping the ids

    func testNamesGetTheIDsOfTheRoster() {
        let seats = seating.stamped(Seats(winner: "Bora", players: ["Ada", "Bora", "Cem"]))
        XCTAssertEqual(seats.playerIDs, ["a", "b", "c"])
        XCTAssertEqual(seats.winnerID, "b")
        XCTAssertEqual(seats.players, ["Ada", "Bora", "Cem"])
    }

    func testCapitalsDoNotMatterByTurkishRulesEither() {
        let roster = Seating(roster: [PartyRules.Entry(id: "i", name: "Irmak"), PartyRules.Entry(id: "d", name: "Deniz")])
        let seats = roster.stamped(Seats(winner: "DENİZ", players: ["ırmak", "DENİZ"]))
        XCTAssertEqual(seats.playerIDs, ["i", "d"])
        XCTAssertEqual(seats.winnerID, "d")
    }

    func testANameOfNobodyGetsAnEmptyID() {
        let seats = seating.stamped(Seats(winner: "Ada", players: ["Ada", "Guest"]))
        XCTAssertEqual(seats.playerIDs, ["a", ""])
    }

    func testAMemoryWithOnlyAWinnerKeepsTheWinnersID() {
        let seats = seating.stamped(Seats(winner: "Cem"))
        XCTAssertNil(seats.playerIDs)
        XCTAssertEqual(seats.winnerID, "c")
    }

    func testAWinnerWhoIsNobodyHasNoID() {
        XCTAssertNil(seating.stamped(Seats(winner: "Guest", players: ["Ada"])).winnerID)
    }

    func testAnIDStaysWhenThePlayerIsRenamed() {
        // The memory still says "Ada"; the roster calls her "Ayla" now.
        let renamed = Seating(roster: [PartyRules.Entry(id: "a", name: "Ayla"), bora])
        let seats = renamed.stamped(Seats(winner: "Ada", winnerID: "a", players: ["Ada", "Bora"], playerIDs: ["a", "b"]))
        XCTAssertEqual(seats.playerIDs, ["a", "b"])
        XCTAssertEqual(seats.winnerID, "a")
    }

    func testAnIDTheRosterNoLongerKnowsGivesWayToTheNamesake() {
        // In a party the phone's own player became the party's: same name, new id.
        let seats = seating.stamped(Seats(winner: "Ada", winnerID: "old", players: ["Ada", "Bora"], playerIDs: ["old", "b"]))
        XCTAssertEqual(seats.playerIDs, ["a", "b"])
        XCTAssertEqual(seats.winnerID, "a")
    }

    func testTheIDOfARemovedPlayerStays() {
        let seats = seating.stamped(Seats(winner: "Ada", players: ["Ada", "Gone"], playerIDs: ["a", "g"]))
        XCTAssertEqual(seats.playerIDs, ["a", "g"])
    }

    func testIDsOfAnotherLengthAreNotTrusted() {
        // The names were changed by a version that knows nothing of ids.
        let seats = seating.stamped(Seats(winner: "Cem", players: ["Bora", "Cem"], playerIDs: ["a", "b", "c"]))
        XCTAssertEqual(seats.playerIDs, ["b", "c"])
    }

    func testAfreshForgetsTheIDs() {
        // The form swapped Ada for Cem: the old ids belong to the old names.
        let seats = seating.stamped(Seats(winner: "Cem", winnerID: "a", players: ["Cem", "Bora"], playerIDs: ["a", "b"]), afresh: true)
        XCTAssertEqual(seats.playerIDs, ["c", "b"])
        XCTAssertEqual(seats.winnerID, "c")
    }

    func testStampingTwiceChangesNothing() {
        let once = seating.stamped(Seats(winner: "Ada", players: ["Ada", "Guest", "Cem"]))
        XCTAssertEqual(seating.stamped(once), once)
    }

    // MARK: Counting by id

    func testAGameCountsForTheRenamedPlayer() {
        let renamed = Seating(roster: [PartyRules.Entry(id: "a", name: "Ayla"), bora])
        let seats = Seats(winner: "Ada", winnerID: "a", players: ["Ada", "Bora"], playerIDs: ["a", "b"])
        let result = renamed.result(of: seats, winners: ["Ada"])
        XCTAssertEqual(result.players, ["Ayla", "Bora"])
        XCTAssertEqual(result.winners, ["Ayla"])

        let records = Standings.records(roster: ["Ayla", "Bora"], games: [result])
        XCTAssertEqual(records.first?.wins, 1)
        XCTAssertEqual(records.last?.games, 1)
    }

    func testWithoutIDsAGameCountsByName() {
        let result = seating.result(of: Seats(winner: "Bora", players: ["Ada", "bora"]), winners: ["Bora"])
        XCTAssertEqual(result.players, ["Ada", "Bora"])
        XCTAssertEqual(result.winners, ["Bora"])
    }

    func testAnIDTheRosterDoesNotKnowFallsBackToTheName() {
        let seats = Seats(winner: "Ada", winnerID: "old", players: ["Ada", "Bora"], playerIDs: ["old", "b"])
        XCTAssertEqual(seating.result(of: seats, winners: ["Ada"]).winners, ["Ada"])
    }

    func testSomeoneNotOnTheRosterKeepsTheirName() {
        let seats = Seats(winner: "Guest", players: ["Ada", "Guest"], playerIDs: ["a", ""])
        let result = seating.result(of: seats, winners: ["Guest"])
        XCTAssertEqual(result.players, ["Ada", "Guest"])
        XCTAssertEqual(result.winners, ["Guest"])
    }

    func testEveryoneWhoSharesAWinIsFoundByID() {
        let renamed = Seating(roster: [PartyRules.Entry(id: "a", name: "Ayla"), bora, cem])
        let seats = Seats(winner: "Ada", winnerID: "a", players: ["Ada", "Bora", "Cem"], playerIDs: ["a", "b", "c"])
        let result = renamed.result(of: seats, winners: ["Ada", "Cem"])
        XCTAssertEqual(result.winners, ["Ayla", "Cem"])
    }

    func testAWinnerOutsideTheListStillCountsAtTheTable() {
        let result = seating.result(of: Seats(winner: "Cem", winnerID: "c"), winners: ["Cem"])
        XCTAssertEqual(result.players, ["Cem"])
    }

    func testTheIDWinsOverANamesake() {
        // "Ada" was renamed to "Ayla", and somebody new is called "Ada" now. The old game
        // stays with the player it was played by.
        let roster = Seating(roster: [PartyRules.Entry(id: "a", name: "Ayla"), PartyRules.Entry(id: "n", name: "Ada")])
        let seats = Seats(winner: "Ada", winnerID: "a", players: ["Ada"], playerIDs: ["a"])
        XCTAssertEqual(roster.result(of: seats, winners: ["Ada"]).winners, ["Ayla"])
    }
}
