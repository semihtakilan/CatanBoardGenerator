import XCTest
@testable import BoardCore

final class GeneratorTests: XCTestCase {
    private func config(_ pack: Pack, _ mode: Mode = .balanced, clusters: Bool = true, ports: Bool = true, seed: Int) -> IslandConfig {
        IslandConfig(pack: pack, mode: mode, avoidClusters: clusters, shufflePorts: ports, seed: seed)
    }

    private func touching(_ g: BoardGeometry) -> [Set<Int>] {
        var result = [Set<Int>](repeating: [], count: g.cells.count)
        for (i, j) in g.adjacency {
            result[i].insert(j)
            result[j].insert(i)
        }
        return result
    }

    // MARK: Pieces and geometry

    func testGeometry() {
        let base = Generator.geometry(for: .base)
        XCTAssertEqual(base.cells.count, 19)
        XCTAssertEqual(base.adjacency.count, 42)
        XCTAssertEqual(base.rings.map(\.count), [12, 6, 1])
        XCTAssertEqual(base.corners.count, 6)
        XCTAssertEqual(base.sea.count, 18)
        let ext = Generator.geometry(for: .ext)
        XCTAssertEqual(ext.cells.count, 30)
        XCTAssertEqual(ext.rings.map(\.count), [16, 10, 4])
        XCTAssertEqual(ext.corners.count, 6)
        XCTAssertEqual(ext.sea.count, 22)
    }

    func testTheBoxContents() {
        // The set's tokens, in the order they are lettered.
        XCTAssertEqual(Rules.numbers(.base).count, 18)
        XCTAssertEqual(Rules.numbers(.ext).count, 28)
        XCTAssertEqual(Rules.numbers(.base).sorted(), [2, 3, 3, 4, 4, 5, 5, 6, 6, 8, 8, 9, 9, 10, 10, 11, 11, 12])
        XCTAssertEqual(Rules.numbers(.ext).sorted(), [2, 2, 3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 6, 8, 8, 8, 9, 9, 9, 10, 10, 10, 11, 11, 11, 12, 12])
        XCTAssertEqual((0..<18).map(Rules.letter).joined(), "ABCDEFGHIJKLMNOPQR")
        XCTAssertEqual((22..<28).map(Rules.letter), ["W", "X", "Y", "Za", "Zb", "Zc"])
        XCTAssertEqual(Array(Rules.numbers(.ext).suffix(3)), [3, 2, 6], "Za 3, Zb 2, Zc 6")
    }

    // MARK: The spiral

    func testSpiralWalksEveryTileOnceWithoutJumping() {
        for pack in Pack.allCases {
            let g = Generator.geometry(for: pack)
            let touching = touching(g)
            for corner in 0..<6 {
                let order = Generator.spiral(g, corner: corner)
                XCTAssertEqual(order.sorted(), Array(g.cells.indices), "\(pack) corner \(corner)")
                XCTAssertEqual(order.first, g.corners[corner])
                for (a, b) in zip(order, order.dropFirst()) {
                    XCTAssertTrue(touching[a].contains(b), "\(pack) corner \(corner): \(a) → \(b) is a jump")
                }
                XCTAssertEqual(Array(order.prefix(g.rings[0].count)).sorted(), g.rings[0].sorted(), "the coast comes first")
            }
            XCTAssertEqual(Set((0..<6).map { Generator.spiral(g, corner: $0).first! }).count, 6)
        }
    }

    func testSpiralTurnsCounterClockwise() {
        // From the left corner of the base board the spiral goes down the left coast first.
        let g = Generator.geometry(for: .base)
        let leftCorner = try! XCTUnwrap(g.corners.firstIndex { g.cells[$0].row == 2 && g.cells[$0].col == 0 })
        let order = Generator.spiral(g, corner: leftCorner)
        XCTAssertEqual(order.prefix(4).map { g.cells[$0].row }, [2, 3, 4, 4])
        XCTAssertEqual(order.last.map { g.cells[$0].row }, 2, "ends in the middle")
        XCTAssertEqual(order.last.map { g.cells[$0].col }, 2)
    }

    func testTokensFollowTheSpiralAlphabetically() {
        for pack in Pack.allCases {
            for mode in Mode.allCases {
                for seed in 1...120 {
                    let island = Generator.make(config(pack, mode, seed: seed))
                    let g = island.geometry
                    XCTAssertTrue(g.corners.contains(island.spiral[0]), "token A starts at a corner")
                    // Walking the spiral and skipping deserts gives A, B, C … with the set's numbers.
                    let walked = island.spiral.filter { island.tiles[$0].terrain != .desert }
                    XCTAssertEqual(walked, island.tokenCells)
                    XCTAssertEqual(walked.map { island.tiles[$0].number }, Rules.numbers(pack))
                    XCTAssertEqual(walked.map { island.tiles[$0].letter }, Rules.numbers(pack).indices.map(Rules.letter))
                    for tile in island.tiles where tile.terrain == .desert {
                        XCTAssertEqual(tile.number, 0)
                        XCTAssertEqual(tile.letter, "")
                    }
                }
            }
        }
    }

    func testSixAndEightNeverTouch() {
        for pack in Pack.allCases {
            for mode in Mode.allCases {
                for seed in 1...300 {
                    XCTAssertEqual(Generator.make(config(pack, mode, seed: seed)).metrics.hot, 0, "\(pack) \(mode) #\(seed)")
                }
            }
        }
    }

    // MARK: Pieces

    func testEveryIslandUsesExactlyTheBoxContents() {
        for pack in Pack.allCases {
            for mode in Mode.allCases {
                for seed in 1...150 {
                    let island = Generator.make(config(pack, mode, seed: seed))
                    for terrain in Terrain.allCases {
                        let ofKind = island.tiles.filter { $0.terrain == terrain }
                        XCTAssertEqual(ofKind.count, Rules.count(terrain, pack))
                        XCTAssertEqual(Set(ofKind.map(\.variant)).count, ofKind.count, "each tile shows a different design")
                    }
                    XCTAssertEqual(island.ports.map(\.type.rawValue).sorted(), Rules.ports(pack).map(\.rawValue).sorted())
                    XCTAssertEqual(Set(island.ports.map { "\(Int($0.x * 100)),\(Int($0.y * 100))" }).count, island.ports.count, "ports share a spot")
                    XCTAssertTrue((31...99).contains(island.score))
                }
            }
        }
    }

    func testPortsSitOnTheSeaNextToTheirTile() {
        for pack in Pack.allCases {
            let island = Generator.make(config(pack, seed: 5))
            let g = island.geometry
            for port in island.ports {
                XCTAssertTrue(g.sea.contains { abs($0.x - port.x) < 0.001 && abs($0.y - port.y) < 0.001 })
                let cell = g.cells[port.cell]
                XCTAssertEqual(((cell.cx - port.x) * (cell.cx - port.x) + (cell.cy - port.y) * (cell.cy - port.y)).squareRoot(), 1, accuracy: 0.01)
                XCTAssertEqual(port.x + port.dx, cell.cx, accuracy: 0.01)
                XCTAssertEqual(port.y + port.dy, cell.cy, accuracy: 0.01)
            }
            // Every other sea hex has a port, so no two ports are neighbours.
            for (a, b) in zip(island.ports, island.ports.dropFirst()) {
                XCTAssertGreaterThan(((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot(), 1.5)
            }
        }
    }

    // MARK: Rules

    func testBalancedIslandsAreBalanced() {
        for pack in Pack.allCases {
            var balanced = 0, random = 0
            for seed in 1...300 {
                let island = Generator.make(config(pack, seed: seed))
                XCTAssertFalse(island.metrics.clumped, "\(pack) #\(seed): resources clump")
                XCTAssertGreaterThanOrEqual(island.score, 85, "\(pack) #\(seed)")
                balanced += island.score
                random += Generator.make(config(pack, .random, seed: seed)).score
            }
            XCTAssertGreaterThan(balanced, random + 300 * 5, "\(pack): balanced mode should clearly beat chance")
        }
    }

    func testClusterSwitchChangesTheOutcome() {
        for pack in Pack.allCases {
            let clumped = (1...200).filter { Generator.make(config(pack, clusters: false, seed: $0)).metrics.clumped }.count
            XCTAssertGreaterThan(clumped, 0, "\(pack): the cluster switch does nothing")
        }
    }

    func testPortsSwitch() {
        for pack in Pack.allCases {
            let fixedA = Generator.make(config(pack, ports: false, seed: 3)).ports.map(\.type)
            let fixedB = Generator.make(config(pack, ports: false, seed: 99)).ports.map(\.type)
            XCTAssertEqual(fixedA, Rules.fixedPorts(pack))
            XCTAssertEqual(fixedA, fixedB)
            let mixedA = Generator.make(config(pack, seed: 3)).ports.map(\.type)
            let mixedB = Generator.make(config(pack, seed: 99)).ports.map(\.type)
            XCTAssertNotEqual(mixedA, mixedB)
            XCTAssertEqual(Rules.fixedPorts(pack).map(\.rawValue).sorted(), Rules.ports(pack).map(\.rawValue).sorted())
        }
    }

    func testSameConfigGivesTheSameIsland() {
        let a = Generator.make(config(.ext, seed: 42)), b = Generator.make(config(.ext, seed: 42))
        XCTAssertEqual(a.tiles, b.tiles)
        XCTAssertEqual(a.ports, b.ports)
        XCTAssertEqual(a.spiral, b.spiral)
        XCTAssertNotEqual(a.tiles, Generator.make(config(.ext, seed: 43)).tiles)
    }

    func testIslandsDiffer() {
        for pack in Pack.allCases {
            let layouts = Set((1...100).map { seed in
                Generator.make(config(pack, seed: seed)).tiles.map { "\($0.terrain.rawValue)\($0.number)" }.joined()
            })
            XCTAssertGreaterThan(layouts.count, 95)
            let corners = Set((1...100).map { Generator.make(config(pack, seed: $0)).spiral[0] })
            XCTAssertEqual(corners.count, 6, "\(pack): the spiral should start from every corner now and then")
        }
    }

    func testConfigSurvivesStorage() throws {
        let c = config(.ext, .random, clusters: false, ports: false, seed: 12)
        XCTAssertEqual(try JSONDecoder().decode(IslandConfig.self, from: JSONEncoder().encode(c)), c)
    }

    func testGenerationIsFast() {
        measure {
            for seed in 1...100 { _ = Generator.make(config(.ext, seed: seed)) }
        }
    }
}
