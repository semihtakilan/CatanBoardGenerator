import SwiftUI
import BoardCore

/// The classic board's coast, drawn over its painted water: pale shallows, the white line of
/// the surf, a narrow strip of sand with grit and pebbles, and rocks a little way offshore.
///
/// It follows the island's own outline, so every board, of either size, gets its beach.
/// Where things lie is decided by the island's number, so a board always looks the same.
struct ClassicShore {
    let island: Island
    let layout: BoardLayout

    /// The sand reaches this far from a coastal tile's middle, in tile widths (the tile's
    /// own edge is at 0.5). Past the edge it is as wide as the sand between two tiles, the
    /// gap between them and a tile's painted rim, so the coast has no beach of its own.
    static let beach: Double = 0.572

    /// One side of a land tile that faces the sea.
    private struct Edge {
        let x: Double, y: Double
        /// Out towards the sea, and along the coast.
        let out: CGVector, along: CGVector
        /// A port lies off this side, so its ship and jetties need the room.
        let port: Bool
    }

    /// The six neighbours of a tile, in tile widths, with the row each lies in.
    private static let neighbours: [(dx: Double, dy: Double, row: Int)] = [
        (1, 0, 0), (0.5, 0.866025, 1), (-0.5, 0.866025, 1), (-1, 0, 0), (-0.5, -0.866025, -1), (0.5, -0.866025, -1),
    ]

    private var coast: [Edge] {
        let cells = island.geometry.cells
        func key(_ x: Double, _ row: Int) -> String { "\(Int((x * 2).rounded()))/\(row)" }
        let land = Set(cells.map { key($0.cx, $0.row) })
        var edges: [Edge] = []
        for (i, cell) in cells.enumerated() {
            for n in ClassicShore.neighbours where !land.contains(key(cell.cx + n.dx, cell.row + n.row)) {
                // A port's direction points from the sea to the tile it serves.
                let port = island.ports.contains { $0.cell == i && -($0.dx * n.dx + $0.dy * n.dy) > 0.95 }
                edges.append(Edge(x: cell.cx, y: cell.cy, out: CGVector(dx: n.dx, dy: n.dy),
                                  along: CGVector(dx: -n.dy, dy: n.dx), port: port))
            }
        }
        return edges
    }

    /// A spot `out` tile widths from the tile's middle towards the sea, `along` the coast.
    private func spot(_ edge: Edge, out: Double, along: Double) -> CGPoint {
        layout.point(edge.x + edge.out.dx * out + edge.along.dx * along,
                     edge.y + edge.out.dy * out + edge.along.dy * along)
    }

    /// How far along the coast a spot `out` from the tile can go and still face this side.
    private func reach(_ out: Double) -> Double { 0.27 * out / 0.5 }

    func draw(in context: inout GraphicsContext, hexagon: (Double, Double, CGFloat) -> Path) {
        let cells = island.geometry.cells
        let u = layout.unit
        let coast = self.coast
        var random = Seeded(island.config.seed)

        // The water pales over the shallows.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: u * 0.16))
            for c in cells {
                layer.fill(hexagon(c.cx, c.cy, 1.72), with: .color(Color(hex: 0x8FD0F2).opacity(0.42)))
            }
        }
        // The surf, where the waves run up the beach.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: u * 0.028))
            for c in cells {
                layer.fill(hexagon(c.cx, c.cy, CGFloat(ClassicShore.beach * 2 + 0.13)), with: .color(.white.opacity(0.85)))
            }
        }

        // Flecks of foam just off the beach, and here and there a few rocks.
        for edge in coast {
            for _ in 0..<7 {
                let out = ClassicShore.beach + random.between(0.045, 0.125)
                let p = spot(edge, out: out, along: random.between(-1, 1) * reach(out))
                let w = u * random.between(0.018, 0.05), h = w * random.between(0.25, 0.4)
                context.fill(Path(ellipseIn: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)),
                             with: .color(.white.opacity(random.between(0.45, 0.8))))
            }
            guard !edge.port, random.next() < 0.42 else { continue }
            let out = ClassicShore.beach + random.between(0.105, 0.205), along = random.between(-0.18, 0.18)
            let side: Double = random.next() < 0.5 ? -1 : 1
            for k in 0..<(1 + Int(random.next() * 2.6)) {
                let p = spot(edge, out: out + random.between(-0.035, 0.035), along: along + Double(k) * 0.055 * side)
                let w = u * random.between(0.028, 0.055), h = w * random.between(0.6, 0.8)
                let rock = CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
                context.stroke(Path(ellipseIn: rock.insetBy(dx: -w * 0.2, dy: -h * 0.22)), with: .color(.white.opacity(0.55)), lineWidth: u * 0.007)
                context.fill(Path(ellipseIn: rock), with: .color(Color(hex: 0x4A4541)))
                context.fill(Path(ellipseIn: CGRect(x: rock.minX + w * 0.12, y: rock.minY + h * 0.08, width: w * 0.55, height: h * 0.5)),
                             with: .color(Color(hex: 0x8E867C)))
            }
        }

        // Wet sand at the water's edge, then the dry beach.
        for c in cells {
            context.fill(hexagon(c.cx, c.cy, CGFloat(ClassicShore.beach * 2 + 0.05)), with: .color(Color(hex: 0xD2B475)))
        }
        for c in cells {
            context.fill(hexagon(c.cx, c.cy, CGFloat(ClassicShore.beach * 2)), with: .color(Color(hex: 0xEEDCA4)))
        }

        // Grit and pebbles on the sand.
        for edge in coast {
            for _ in 0..<7 {
                let out = random.between(0.5, ClassicShore.beach - 0.01)
                let p = spot(edge, out: out, along: random.between(-1, 1) * reach(out))
                let r = u * random.between(0.005, 0.012)
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                             with: .color(Color(hex: 0x9A8457).opacity(random.between(0.3, 0.65))))
            }
            for _ in 0..<1 {
                let out = random.between(0.52, ClassicShore.beach - 0.02)
                let p = spot(edge, out: out, along: random.between(-1, 1) * reach(out))
                let w = u * random.between(0.014, 0.024), h = w * 0.72
                let pebble = CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
                context.fill(Path(ellipseIn: pebble), with: .color(Color(hex: 0x8A7E6E)))
                context.fill(Path(ellipseIn: CGRect(x: pebble.minX + w * 0.15, y: pebble.minY + h * 0.1, width: w * 0.5, height: h * 0.45)),
                             with: .color(Color(hex: 0xC7BBA6)))
            }
        }
    }
}

/// The classic board's jetties: from each corner a port serves, a boardwalk runs off the
/// beach into the water, the two leaning a little apart like the arms of a harbour.
struct ClassicJetties: View {
    let ports: [BoardCore.Port]
    let layout: BoardLayout

    var body: some View {
        Canvas { context, _ in
            let u = layout.unit
            for port in ports {
                // Across the port, along the coast it faces.
                let nx = -port.dy, ny = port.dx
                for side in [-1.0, 1.0] {
                    let start = layout.point(port.x + port.dx * 0.5 + nx * 0.2887 * side, port.y + port.dy * 0.5 + ny * 0.2887 * side)
                    let end = layout.point(port.x + port.dx * 0.12 + nx * 0.34 * side, port.y + port.dy * 0.12 + ny * 0.34 * side)
                    jetty(&context, from: start, to: end, unit: u)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func jetty(_ context: inout GraphicsContext, from start: CGPoint, to end: CGPoint, unit u: CGFloat) {
        let length = max(1, hypot(end.x - start.x, end.y - start.y))
        let ax = (end.x - start.x) / length, ay = (end.y - start.y) / length
        let half = u * 0.034
        func at(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: start.x + ax * a - ay * b, y: start.y + ay * a + ax * b) }

        var deck = Path()
        deck.addLines([at(0, -half), at(length, -half), at(length, half), at(0, half)])
        deck.closeSubpath()
        // Its shadow on the water.
        context.fill(deck.offsetBy(dx: u * 0.014, dy: u * 0.02), with: .color(.black.opacity(0.22)))
        // Posts standing in the water, half hidden under the boards.
        let post = u * 0.013
        for a in [length * 0.6, length - post] {
            for b in [-half, half] {
                let c = at(a, b)
                context.fill(Path(ellipseIn: CGRect(x: c.x - post, y: c.y - post, width: post * 2, height: post * 2)),
                             with: .color(Color(hex: 0x3E2918)))
            }
        }
        context.fill(deck, with: .color(Color(hex: 0xB4885A)))
        // The boards across it, and the beams along its sides.
        var boards = Path()
        var a = u * 0.02
        while a < length {
            boards.move(to: at(a, -half))
            boards.addLine(to: at(a, half))
            a += u * 0.026
        }
        context.stroke(boards, with: .color(Color(hex: 0x6E4C2E).opacity(0.75)), lineWidth: max(0.5, u * 0.005))
        var beams = Path()
        beams.move(to: at(0, -half))
        beams.addLine(to: at(length, -half))
        beams.addLine(to: at(length, half))
        beams.addLine(to: at(0, half))
        context.stroke(beams, with: .color(Color(hex: 0x4A3220)), style: StrokeStyle(lineWidth: max(1, u * 0.012), lineJoin: .round))
    }
}

/// Repeatable random numbers, so the same island always gets the same beach.
private struct Seeded {
    private var state: UInt64

    init(_ seed: Int) {
        state = UInt64(bitPattern: Int64(seed)) &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5_4A32_D192_ED03
    }

    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(UInt64(1) << 53)
    }

    mutating func between(_ low: Double, _ high: Double) -> Double {
        low + (high - low) * next()
    }
}
