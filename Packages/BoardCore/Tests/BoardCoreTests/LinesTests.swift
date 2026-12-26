import XCTest
@testable import BoardCore

final class LinesTests: XCTestCase {
    func testSixOlderMemoriesFillThreeLines() {
        // Seven memories: the newest hangs apart, six are on the lines, two, one and three.
        let hooks = Lines.hooks(kept: Array(repeating: nil, count: 6))
        XCTAssertEqual(hooks, [0, 1, 2, 3, 4, 5])
        let lines = Lines.lines(for: hooks)
        XCTAssertEqual(lines.map(\.hooks), [[5, 4, 3], [2], [1, 0]])
        XCTAssertEqual(lines.map(\.number), [2, 1, 0])
    }

    func testNothingMovesWhenMoreCome() {
        var kept: [Int?] = []
        var before: [Lines.Line] = []
        for _ in 0..<60 {
            kept.append(nil)
            let hooks = Lines.hooks(kept: kept)
            XCTAssertEqual(Array(hooks.dropLast()), kept.dropLast().map { $0! })
            let lines = Lines.lines(for: hooks)
            // Every line but the top one is as it was, and the top one only gained a memory.
            let old = Dictionary(uniqueKeysWithValues: before.map { ($0.number, $0) })
            for line in lines.dropFirst() where line.number != before.first?.number { XCTAssertEqual(line, old[line.number]) }
            kept = hooks
            before = lines
        }
        XCTAssertEqual(before.reduce(0) { $0 + $1.hooks.compactMap { $0 }.count }, 60)
    }

    func testALateOldMemoryGoesOnTopAndMovesNobody() {
        // The second is older than those already hanging, but was added after them.
        XCTAssertEqual(Lines.hooks(kept: [0, nil, 1, 2]), [0, 3, 1, 2])
    }

    func testADeletedMemoryLeavesItsPlaceEmpty() {
        let lines = Lines.lines(for: [0, 2, 3, 5])
        XCTAssertEqual(lines.map(\.hooks), [[5, nil, 3], [2], [nil, 0]])
        // A line with nothing left on it is taken down; the others keep their shape.
        XCTAssertEqual(Lines.lines(for: [0, 1, 3]).map(\.hooks), [[nil, nil, 3], [1, 0]])
    }

    func testHiddenAndDoubledHooks() {
        XCTAssertEqual(Lines.hooks(kept: [0, nil], taken: [4]), [0, 5])
        XCTAssertEqual(Lines.hooks(kept: [1, 1, nil]), [1, 2, 3])
        XCTAssertEqual(Lines.hooks(kept: [-3]), [0])
        XCTAssertTrue(Lines.lines(for: []).isEmpty)
    }

    func testSinglesTakeTurns() {
        let ones = Lines.lines(for: Array(0..<200)).filter { $0.size == 1 }.reversed().map(\.leansLeft)
        for (index, left) in ones.enumerated() { XCTAssertEqual(left, index.isMultiple(of: 2)) }
    }
}
