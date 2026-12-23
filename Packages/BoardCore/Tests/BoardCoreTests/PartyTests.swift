import XCTest
@testable import BoardCore

final class PartyTests: XCTestCase {
    private typealias Entry = PartyRules.Entry
    private let early = Date(timeIntervalSince1970: 100)
    private let late = Date(timeIntervalSince1970: 200)

    // MARK: Names

    func testNamesMatchWhateverTheirCapitals() {
        XCTAssertTrue(PartyRules.sameName("Ada", "ada"))
        XCTAssertTrue(PartyRules.sameName("IŞIK", "ışık"))
        XCTAssertTrue(PartyRules.sameName("İpek", "ipek"))
        XCTAssertTrue(PartyRules.sameName("Irmak", "irmak"))
        XCTAssertFalse(PartyRules.sameName("Ada", "Adam"))
    }

    // MARK: Who may change what

    func testPrivateMemoryIsAlwaysItsOwners() {
        XCTAssertTrue(PartyRules.canChangeMemory(shared: false, author: nil, me: nil))
        XCTAssertTrue(PartyRules.canChangeMemory(shared: false, author: "someone", me: "me"))
    }

    func testSharedMemoryIsChangedByItsAuthorOnly() {
        XCTAssertTrue(PartyRules.canChangeMemory(shared: true, author: "me", me: "me"))
        XCTAssertFalse(PartyRules.canChangeMemory(shared: true, author: "friend", me: "me"))
        XCTAssertFalse(PartyRules.canChangeMemory(shared: true, author: "friend", me: nil))
        XCTAssertTrue(PartyRules.canChangeMemory(shared: true, author: nil, me: "me"), "no known author: open to everyone")
    }

    func testProfilesBelongToTheirOwners() {
        XCTAssertTrue(PartyRules.canChangePlayer(shared: true, owner: "me", me: "me"))
        XCTAssertFalse(PartyRules.canChangePlayer(shared: true, owner: "friend", me: "me"))
        XCTAssertTrue(PartyRules.canChangePlayer(shared: true, owner: nil, me: "me"), "a guest is everyone's to change")
        XCTAssertTrue(PartyRules.canChangePlayer(shared: false, owner: nil, me: nil))
    }

    func testProfilesAreNotDeleted() {
        XCTAssertFalse(PartyRules.canDeletePlayer(shared: true, owner: "me"))
        XCTAssertFalse(PartyRules.canDeletePlayer(shared: true, owner: "friend"))
        XCTAssertTrue(PartyRules.canDeletePlayer(shared: true, owner: nil))
        XCTAssertTrue(PartyRules.canDeletePlayer(shared: false, owner: nil))
    }

    func testCommentsAreDeletedByTheirWriter() {
        XCTAssertTrue(PartyRules.canDeleteComment(author: "me", me: "me"))
        XCTAssertFalse(PartyRules.canDeleteComment(author: "friend", me: "me"))
        XCTAssertFalse(PartyRules.canDeleteComment(author: nil, me: "me"))
        XCTAssertFalse(PartyRules.canDeleteComment(author: "me", me: nil))
    }

    // MARK: Conflicts

    func testTheLaterChangeWins() {
        XCTAssertTrue(PartyRules.localWins(localChanged: late, partyChanged: early))
        XCTAssertFalse(PartyRules.localWins(localChanged: early, partyChanged: late))
        XCTAssertFalse(PartyRules.localWins(localChanged: early, partyChanged: early), "a tie keeps the party's copy")
        XCTAssertTrue(PartyRules.localWins(localChanged: early, partyChanged: nil))
        XCTAssertFalse(PartyRules.localWins(localChanged: nil, partyChanged: early))
        XCTAssertFalse(PartyRules.localWins(localChanged: nil, partyChanged: nil))
    }

    // MARK: Rosters meeting

    func testKnownPlayerIsUpdatedEvenUnderANewName() {
        let roster = [Entry(id: "1", name: "Ada", shared: true), Entry(id: "2", name: "Bora")]
        XCTAssertEqual(PartyRules.landing(of: Entry(id: "1", name: "Adile", shared: true), on: roster), .update(id: "1"))
    }

    func testOwnPlayerWithTheSameNameBecomesThePartys() {
        let roster = [Entry(id: "local", name: "bora")]
        XCTAssertEqual(PartyRules.landing(of: Entry(id: "party", name: "Bora", shared: true), on: roster), .adopt(id: "local"))
    }

    func testSecondSharedPlayerWithTheSameNameIsADuplicate() {
        let roster = [Entry(id: "1", name: "Cem", shared: true)]
        XCTAssertEqual(PartyRules.landing(of: Entry(id: "2", name: "cem", shared: true), on: roster), .duplicate(of: "1"))
    }

    func testStrangerIsInserted() {
        let roster = [Entry(id: "1", name: "Ada")]
        XCTAssertEqual(PartyRules.landing(of: Entry(id: "2", name: "Deniz", shared: true), on: roster), .insert)
        XCTAssertEqual(PartyRules.landing(of: Entry(id: "2", name: "Deniz", shared: true), on: []), .insert)
    }

    func testSurvivorIsTheSameWhicheverWayItIsAsked() {
        let profile = Entry(id: "b", name: "Cem", owner: "friend", createdAt: late, shared: true)
        let guest = Entry(id: "a", name: "Cem", createdAt: early, shared: true)
        XCTAssertEqual(PartyRules.survivor(profile, guest), profile, "a profile outlives a guest")
        XCTAssertEqual(PartyRules.survivor(guest, profile), profile)

        let older = Entry(id: "z", name: "Cem", createdAt: early, shared: true)
        let newer = Entry(id: "a", name: "Cem", createdAt: late, shared: true)
        XCTAssertEqual(PartyRules.survivor(older, newer), older)
        XCTAssertEqual(PartyRules.survivor(newer, older), older)

        let first = Entry(id: "a", name: "Cem", createdAt: early, shared: true)
        let second = Entry(id: "b", name: "Cem", createdAt: early, shared: true)
        XCTAssertEqual(PartyRules.survivor(first, second), first)
        XCTAssertEqual(PartyRules.survivor(second, first), first)
    }

    func testNewcomerPicksAmongPlayersThatAreNobodysProfile() {
        let roster = [
            Entry(id: "1", name: "Ada", owner: "founder", shared: true),
            Entry(id: "2", name: "Bora", shared: true),
            Entry(id: "3", name: "Cem"),
            Entry(id: "4", name: "Deniz", shared: true),
        ]
        XCTAssertEqual(PartyRules.unclaimed(roster).map(\.name), ["Bora", "Deniz"])
    }

    // MARK: Comments

    func testCommentsAreTrimmedAndCut() {
        XCTAssertEqual(PartyRules.tidyComment("  rematch!\n"), "rematch!")
        XCTAssertNil(PartyRules.tidyComment(" \n "))
        XCTAssertEqual(PartyRules.tidyComment(String(repeating: "a", count: 900))?.count, PartyRules.commentLimit)
    }
}
