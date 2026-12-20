import Foundation

/// Small deterministic generator (mulberry32), so "Ada #7" is the same island every time.
struct SeededRandom {
    private var state: UInt32

    init(seed: UInt32) { state = seed }

    /// Uniform in 0..<1.
    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = (state ^ (state >> 15)) &* (1 | state)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }

    mutating func index(below count: Int) -> Int {
        Int((next() * Double(count)).rounded(.down))
    }

    mutating func shuffled<T>(_ items: [T]) -> [T] {
        var a = items
        var i = a.count - 1
        while i > 0 {
            let j = index(below: i + 1)
            a.swapAt(i, j)
            i -= 1
        }
        return a
    }
}

public enum Generator {
    static let hexHeight = 1.1547
    static let rowStep = hexHeight * 0.75

    // MARK: Geometry

    public static func geometry(for pack: Pack) -> BoardGeometry {
        let rows = Rules.rows(pack)
        let widest = rows.max() ?? 0

        var cells: [Cell] = []
        for (ri, n) in rows.enumerated() {
            let offset = Double(widest - n) / 2
            for c in 0..<n {
                cells.append(Cell(row: ri, col: c, cx: offset + Double(c) + 0.5, cy: Double(ri) * rowStep + hexHeight / 2))
            }
        }

        var adjacency: [(Int, Int)] = []
        var neighbours = [Set<Int>](repeating: [], count: cells.count)
        for i in 0..<cells.count {
            for j in (i + 1)..<max(i + 1, cells.count) where distance(cells[i], cells[j]) < 1.05 {
                adjacency.append((i, j))
                neighbours[i].insert(j)
                neighbours[j].insert(i)
            }
        }

        let width = Double(widest)
        let height = Double(rows.count - 1) * rowStep + hexHeight
        let mx = width / 2, my = height / 2
        // Counter-clockwise as seen on the table (y grows downwards on screen).
        func angle(_ x: Double, _ y: Double) -> Double { atan2(-(y - my), x - mx) }

        // Peel the land ring by ring, from the coast inwards.
        var rings: [[Int]] = []
        var left = Set(cells.indices)
        while !left.isEmpty {
            let ring = left.filter { neighbours[$0].intersection(left).count < 6 }
                .sorted { angle(cells[$0].cx, cells[$0].cy) < angle(cells[$1].cx, cells[$1].cy) }
            rings.append(ring)
            left.subtract(ring)
        }
        let corners = (rings.first ?? []).filter { neighbours[$0].count == 3 }

        // The sea hexes are the neighbours of land that are not land themselves.
        let steps: [(Double, Double)] = [(1, 0), (0.5, rowStep), (-0.5, rowStep), (-1, 0), (-0.5, -rowStep), (0.5, -rowStep)]
        var seen = Set<String>()
        var sea: [Point] = []
        for cell in cells {
            for (dx, dy) in steps {
                let x = cell.cx + dx, y = cell.cy + dy
                if cells.contains(where: { abs($0.cx - x) < 0.01 && abs($0.cy - y) < 0.01 }) { continue }
                if seen.insert("\(Int((x * 100).rounded()))/\(Int((y * 100).rounded()))").inserted {
                    sea.append(Point(x: x, y: y))
                }
            }
        }
        sea.sort { angle($0.x, $0.y) < angle($1.x, $1.y) }

        return BoardGeometry(cells: cells, adjacency: adjacency, width: width, height: height, sea: sea, rings: rings, corners: corners)
    }

    private static func distance(_ a: Cell, _ b: Cell) -> Double {
        ((a.cx - b.cx) * (a.cx - b.cx) + (a.cy - b.cy) * (a.cy - b.cy)).squareRoot()
    }

    /// Every cell in the order a spiral visits it: around the coast counter-clockwise from
    /// the given corner, then around each inner ring, ending in the middle.
    public static func spiral(_ g: BoardGeometry, corner: Int) -> [Int] {
        var touching = [Set<Int>](repeating: [], count: g.cells.count)
        for (i, j) in g.adjacency {
            touching[i].insert(j)
            touching[j].insert(i)
        }
        var order: [Int] = []
        var previousStart = g.corners[corner % max(1, g.corners.count)]
        for (level, ring) in g.rings.enumerated() {
            var start = 0
            if level == 0 {
                start = ring.firstIndex(of: previousStart) ?? 0
            } else {
                // Step inwards next to where the previous ring began.
                let next = ring.indices.filter { touching[previousStart].contains(ring[$0]) }
                if next.count == 2 {
                    start = next[1] - next[0] == 1 ? next[0] : next[1]
                } else if let only = next.first {
                    start = only
                }
            }
            order.append(contentsOf: ring[start...])
            order.append(contentsOf: ring[..<start])
            previousStart = ring[start]
        }
        return order
    }

    // MARK: Scoring

    public static func measure(_ tiles: [Tile], _ g: BoardGeometry, _ pack: Pack) -> Metrics {
        var hot = 0, sameResource = 0
        for (i, j) in g.adjacency {
            let a = tiles[i], b = tiles[j]
            if (a.number == 6 || a.number == 8) && (b.number == 6 || b.number == 8) { hot += 1 }
            if a.terrain == b.terrain && a.terrain != .desert { sameResource += 1 }
        }
        var pips: [Terrain: Int] = [:]
        var land = 0, total = 0
        for t in Terrain.resources {
            pips[t] = 0
            land += Rules.count(t, pack)
        }
        for tile in tiles where tile.number != 0 {
            let p = Rules.pips(tile.number)
            pips[tile.terrain, default: 0] += p
            total += p
        }
        var deviation = 0.0
        for t in Terrain.resources {
            deviation += abs(Double(pips[t] ?? 0) - Double(total * Rules.count(t, pack)) / Double(land))
        }
        return Metrics(hot: hot, sameResource: sameResource, pips: pips, totalPips: total,
                       deviation: deviation, allow: pack == .base ? 1 : 3)
    }

    /// How good a board is under the rules that are switched on.
    static func rank(_ m: Metrics, _ c: IslandConfig) -> (raw: Double, ok: Bool, value: Double) {
        let over = max(0, m.sameResource - m.allow)
        var raw = 100.0
        if c.avoidClusters { raw -= Double(over * 4) }
        raw -= m.deviation / Double(m.totalPips) * 60
        let ok = !c.avoidClusters || m.sameResource <= m.allow + 1
        return (raw, ok, raw + (ok ? 1000 : 0))
    }

    /// The balance shown to the player. Always judged on every criterion,
    /// whichever rules were switched on.
    public static func score(_ m: Metrics) -> Int {
        let raw = 100.0 - Double(max(0, m.sameResource - m.allow) * 4) - m.deviation / Double(m.totalPips) * 60
        return max(31, min(99, Int((raw + 0.5).rounded(.down))))
    }

    // MARK: Building an island

    /// Lays the number tokens along the spiral in alphabetical order, skipping deserts.
    static func tiles(_ terrains: [Terrain], along spiral: [Int], _ pack: Pack) -> [Tile] {
        let numbers = Rules.numbers(pack)
        var result = terrains.map { Tile(terrain: $0, number: 0, letter: "", variant: 0) }
        var next = 0
        for cell in spiral where terrains[cell] != .desert && next < numbers.count {
            result[cell] = Tile(terrain: terrains[cell], number: numbers[next], letter: Rules.letter(next), variant: 0)
            next += 1
        }
        return result
    }

    public static func make(_ c: IslandConfig) -> Island {
        let pack = c.pack
        let g = geometry(for: pack)

        var seed = (UInt64(max(0, c.seed)) &* 2_654_435_761) % 4_294_967_296
        if pack == .ext { seed += 101 }
        if c.mode == .random { seed += 7 }
        var random = SeededRandom(seed: UInt32(truncatingIfNeeded: seed))

        var bag: [Terrain] = []
        for t in Terrain.allCases {
            bag.append(contentsOf: [Terrain](repeating: t, count: Rules.count(t, pack)))
        }
        var terrains = random.shuffled(bag)
        var corner = random.index(below: g.corners.count)
        let spirals = g.corners.indices.map { spiral(g, corner: $0) }

        var placed = tiles(terrains, along: spirals[corner], pack)
        var metrics = measure(placed, g, pack)
        var best = rank(metrics, c)

        if c.mode == .balanced {
            // The numbers are fixed by the spiral, so balance comes from where the terrains
            // lie and which corner the spiral starts from.
            let count = terrains.count
            var tries = 0
            while tries < 6000 && !(best.ok && best.raw >= 92) {
                tries += 1
                var candidate = terrains
                var candidateCorner = corner
                if random.next() < 0.12 {
                    candidateCorner = random.index(below: g.corners.count)
                    if candidateCorner == corner { continue }
                } else {
                    let i = random.index(below: count), j = random.index(below: count)
                    if candidate[i] == candidate[j] { continue }
                    candidate.swapAt(i, j)
                }
                let p2 = tiles(candidate, along: spirals[candidateCorner], pack)
                let m2 = measure(p2, g, pack)
                let r2 = rank(m2, c)
                if r2.value >= best.value {
                    terrains = candidate
                    corner = candidateCorner
                    placed = p2
                    metrics = m2
                    best = r2
                }
            }
        }

        // Which design of each terrain goes where: only for looks, so decided last.
        var used: [Terrain: Int] = [:]
        var offsets: [Terrain: Int] = [:]
        for t in Terrain.allCases { offsets[t] = random.index(below: 6) }
        let finished = placed.map { tile -> Tile in
            let n = used[tile.terrain, default: 0]
            used[tile.terrain] = n + 1
            return Tile(terrain: tile.terrain, number: tile.number, letter: tile.letter, variant: n + (offsets[tile.terrain] ?? 0))
        }

        // Ports: one on every other sea hex, each facing the tile nearest the island's middle.
        let order = c.shufflePorts ? random.shuffled(Rules.ports(pack)) : Rules.fixedPorts(pack)
        let mx = g.width / 2, my = g.height / 2
        let ports: [Port] = order.enumerated().compactMap { i, type in
            let slot = (i * g.sea.count / order.count) % g.sea.count
            let sea = g.sea[slot]
            let towardsMiddle = (x: mx - sea.x, y: my - sea.y)
            var bestCell = -1
            var bestDot = -Double.infinity
            for (index, cell) in g.cells.enumerated() {
                let dx = cell.cx - sea.x, dy = cell.cy - sea.y
                let d = (dx * dx + dy * dy).squareRoot()
                guard d < 1.05 else { continue }
                let dot = (dx * towardsMiddle.x + dy * towardsMiddle.y) / d
                if dot > bestDot + 1e-9 {
                    bestDot = dot
                    bestCell = index
                }
            }
            guard bestCell >= 0 else { return nil }
            let cell = g.cells[bestCell]
            let dx = cell.cx - sea.x, dy = cell.cy - sea.y
            let d = (dx * dx + dy * dy).squareRoot()
            return Port(type: type, x: sea.x, y: sea.y, cell: bestCell, dx: dx / d, dy: dy / d)
        }

        let spiralOrder = spirals[corner]
        return Island(config: c, geometry: g, tiles: finished, spiral: spiralOrder,
                      tokenCells: spiralOrder.filter { finished[$0].number != 0 },
                      metrics: metrics, score: score(metrics), ports: ports)
    }
}
