import SwiftUI
import BoardCore

/// A pointy-top hexagon filling its frame.
struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.25))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.75))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.75))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.25))
        p.closeSubpath()
        return p
    }
}

/// What the step-by-step setup is showing.
enum SetupStage: Equatable {
    /// Placing this tile; the ones after it are not on the table yet.
    case tile(Int)
    /// Placing this row of tiles, counted from the back.
    case row(Int)
    /// Laying the number tokens along the spiral.
    case tokens
    case ports
}

/// Where the island's pieces land on screen.
///
/// The classic look is seen from straight above. The 3D look is seen the way the set's
/// pictures were rendered: from 70° up, so depth is a little foreshortened and height rises.
struct BoardLayout {
    let look: Look
    /// Points per tile width.
    let unit: CGFloat
    let origin: CGPoint
    /// The corners of the sea frame on the table: the outline the board is cut to.
    let frame: [CGPoint]

    /// sin 70°: how much depth is left on screen.
    static let foreshortening: CGFloat = 0.9397
    /// cos 70°: how far a unit of height rises on screen.
    static let rise: CGFloat = 0.3420
    /// One millimetre of the printed set, whose frames are 78.8 mm across.
    static let mm: Double = 1 / 78.8

    var squash: CGFloat { look == .set3d ? BoardLayout.foreshortening : 1 }

    /// - Parameter bleed: let the side tips of the sea frame run off the edges, so the
    ///   island is as large as the width allows. Otherwise the whole frame is fitted in.
    init(geometry g: BoardGeometry, look: Look, size: CGSize, bleed: Bool = false) {
        self.look = look
        let squash: CGFloat = look == .set3d ? BoardLayout.foreshortening : 1
        // The frame runs through the ring of sea hexes, a little outside their middles.
        let cx = g.width / 2, cy = g.height / 2
        let frame = BoardLayout.hull(g.sea.map { CGPoint(x: $0.x, y: $0.y) })
            .map { CGPoint(x: cx + ($0.x - cx) * 1.07, y: cy + ($0.y - cy) * 1.07) }
        self.frame = frame
        let xs = frame.map(\.x), ys = frame.map(\.y)
        let frameWidth = (xs.max() ?? g.width) - (xs.min() ?? 0)
        let frameHeight = ((ys.max() ?? g.height) - (ys.min() ?? 0)) * squash
        // A good half tile each side of the land keeps the ports on screen.
        let width = bleed ? g.width + 1.2 : frameWidth + 0.12
        let height = frameHeight + 0.2
        unit = max(1, min(size.width / width, size.height / height))
        origin = CGPoint(x: size.width / 2 - cx * unit, y: size.height / 2 - cy * unit * squash - 0.02 * unit)
    }

    /// The convex outline around some points, in order.
    private static func hull(_ points: [CGPoint]) -> [CGPoint] {
        let sorted = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard sorted.count > 2 else { return sorted }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for p in sorted {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 1e-9 { lower.removeLast() }
            lower.append(p)
        }
        for p in sorted.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 1e-9 { upper.removeLast() }
            upper.append(p)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    /// The sea frame's outline on screen.
    var framePath: Path {
        var path = Path()
        path.addLines(frame.map { point(Double($0.x), Double($0.y)) })
        path.closeSubpath()
        return path
    }

    /// Screen position of a spot on the table, `height` above it.
    func point(_ x: Double, _ y: Double, height: Double = 0) -> CGPoint {
        CGPoint(x: origin.x + x * unit,
                y: origin.y + y * unit * squash - (look == .set3d ? height * BoardLayout.rise * unit : 0))
    }

    /// Where a tile's number token lies: in the middle of a classic tile, on the round
    /// pad at the front of a printed one.
    func token(_ cell: Cell) -> CGPoint {
        look == .set3d
            ? point(cell.cx, cell.cy + 17.5 * BoardLayout.mm, height: 10.25 * BoardLayout.mm)
            : point(cell.cx, cell.cy)
    }
}

// MARK: Pieces

/// A number token drawn in code: the classic look's tokens, and the ones in lists.
struct NumberToken: View {
    let number: Int
    var size: CGFloat = 26

    var body: some View {
        let hot = number == 6 || number == 8
        ZStack {
            Circle().fill(Color(hex: 0xE7D0A2))
            Circle().strokeBorder(Color(hex: 0x1E1610), lineWidth: max(0.75, size * 0.03))
            VStack(spacing: -size * 0.03) {
                Text(verbatim: "\(number)")
                    .font(.system(size: size * 0.56, weight: .black))
                    .fontWidth(.condensed)
                    .fixedSize()
                HStack(spacing: size * 0.03) {
                    ForEach(0..<Rules.pips(number), id: \.self) { _ in
                        Circle().frame(width: size * 0.07, height: size * 0.07)
                    }
                }
            }
            .foregroundStyle(hot ? Color(hex: 0xD9291C) : Color(hex: 0x120D09))
            .offset(y: -size * 0.01)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Number \(number)")
    }
}

/// The printed set's token, lying on the table.
struct PrintedToken: View {
    let number: Int
    var width: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let height = width * BoardLayout.foreshortening
        ZStack {
            Ellipse().fill(Color(hex: 0x9B8C66)).frame(width: width, height: height).offset(y: max(1, width * 0.06))
            if let art = PieceArt.token(number, pixels: width * 27 / 26 * displayScale) {
                // The picture is 27 mm across, the token in it 26 mm.
                Image(uiImage: art)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: width * 27 / 26, height: height * 27 / 26)
            } else {
                NumberToken(number: number, size: width).scaleEffect(x: 1, y: BoardLayout.foreshortening)
            }
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1.5)
    }
}

/// The marker that says what a port trades: a picture of the resource itself, ringed in
/// the resource's colour, or "3:1".
struct PortChip: View {
    let type: PortType
    var size: CGFloat = 26

    var body: some View {
        let picture = type.terrain.flatMap(PieceArt.resource)
        ZStack {
            if let terrain = type.terrain, let picture {
                Circle().fill(Color(hex: 0xFFF8E7))
                ResourcePicture(image: picture, side: size * 0.74)
                Circle().strokeBorder(terrain.info.face, lineWidth: max(1.5, size * 0.085))
            } else if let terrain = type.terrain {
                Circle().fill(terrain.info.face)
                PrintIcon(terrain.info.symbol, size: size * 0.62)
                    .foregroundStyle(terrain.info.ink)
            } else {
                Circle().fill(Color(hex: 0xFFF8E7))
                Text(verbatim: "3:1")
                    .font(.system(size: size * 0.4, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
            }
            Circle().strokeBorder(type.terrain == nil ? Theme.chocolate.opacity(0.55) : .white.opacity(0.9), lineWidth: max(1, size * 0.07))
                .opacity(picture == nil ? 1 : 0)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
    }
}

/// A resource's picture at marker size, with a hair of shadow so pale things (a sheep,
/// a wheat sheaf) stand clear of the pale ground they are shown on.
struct ResourcePicture: View {
    let image: UIImage
    let side: CGFloat

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: side, height: side)
            .shadow(color: Color(hex: 0x2B1D14).opacity(0.55), radius: max(0.4, side * 0.02), y: side * 0.015)
            .accessibilityHidden(true)
    }
}

/// The flat board's port: a little sailing ship moored off the jetties, its sail saying
/// what the port trades.
private struct ClassicPortShip: View {
    let type: PortType
    /// Points per tile width.
    let unit: CGFloat

    static let size = CGSize(width: 0.49, height: 0.52)

    var body: some View {
        let w = unit * ClassicPortShip.size.width, h = unit * ClassicPortShip.size.height
        ZStack {
            Canvas { context, size in
                let W = size.width, H = size.height
                let line = unit * 0.008
                func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: W * x, y: H * y) }

                // The water stirred round the hull.
                context.fill(Path(ellipseIn: CGRect(x: W * 0.02, y: H * 0.87, width: W * 0.96, height: H * 0.11)),
                             with: .color(.white.opacity(0.5)))

                // The hull, bow to the right.
                var hull = Path()
                hull.move(to: at(0.06, 0.78))
                hull.addLine(to: at(0.84, 0.78))
                hull.addQuadCurve(to: at(0.99, 0.69), control: at(0.93, 0.78))
                hull.addQuadCurve(to: at(0.76, 0.94), control: at(0.95, 0.90))
                hull.addLine(to: at(0.20, 0.94))
                hull.addQuadCurve(to: at(0.06, 0.78), control: at(0.08, 0.92))
                hull.closeSubpath()
                context.fill(hull, with: .linearGradient(Gradient(colors: [Color(hex: 0xA0703F), Color(hex: 0x5A3920)]),
                                                         startPoint: at(0, 0.78), endPoint: at(0, 0.94)))
                var strake = Path()
                strake.move(to: at(0.12, 0.855))
                strake.addLine(to: at(0.88, 0.855))
                context.stroke(strake, with: .color(Color(hex: 0x3B2414).opacity(0.55)), lineWidth: line * 0.8)
                context.stroke(hull, with: .color(Color(hex: 0x3B2414)), lineWidth: line)

                // Mast and pennant.
                var mast = Path()
                mast.move(to: at(0.5, 0.80))
                mast.addLine(to: at(0.5, 0.03))
                context.stroke(mast, with: .color(Color(hex: 0x4A2F1B)), lineWidth: unit * 0.014)
                var flag = Path()
                flag.move(to: at(0.5, 0.02))
                flag.addLine(to: at(0.65, 0.05))
                flag.addLine(to: at(0.5, 0.085))
                flag.closeSubpath()
                context.fill(flag, with: .color(Color(hex: 0xC8452C)))

                // The sail, filling with the wind.
                let top: CGFloat = 0.09, bottom: CGFloat = 0.70, left: CGFloat = 0.17, right: CGFloat = 0.83
                var sail = Path()
                sail.move(to: at(left, top))
                sail.addLine(to: at(right, top))
                sail.addQuadCurve(to: at(right - 0.02, bottom), control: at(right + 0.05, (top + bottom) / 2))
                sail.addQuadCurve(to: at(left + 0.02, bottom), control: at(0.5, bottom + 0.07))
                sail.addQuadCurve(to: at(left, top), control: at(left - 0.05, (top + bottom) / 2))
                context.fill(sail, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFF9EA), Color(hex: 0xE4D5B2)]),
                                                         startPoint: at(left, top), endPoint: at(right, bottom)))
                context.stroke(sail, with: .color(Color(hex: 0x8A775A)), lineWidth: line)
                var yard = Path()
                yard.move(to: at(0.11, top))
                yard.addLine(to: at(0.89, top))
                context.stroke(yard, with: .color(Color(hex: 0x4A2F1B)), style: StrokeStyle(lineWidth: unit * 0.014, lineCap: .round))
            }
            VStack(spacing: 0) {
                if let terrain = type.terrain, let picture = PieceArt.resource(terrain) {
                    // The picture has most of the sail: it is what tells the ports apart.
                    ResourcePicture(image: picture, side: unit * 0.2)
                        .frame(height: unit * 0.185)
                } else if let terrain = type.terrain {
                    PrintIcon(terrain.info.symbol, size: unit * 0.13)
                        .foregroundStyle(ClassicPortShip.ink(terrain))
                        .frame(height: unit * 0.12)
                } else {
                    Text(verbatim: "?")
                        .font(.system(size: unit * 0.12, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: 0x3D2B1F))
                        .frame(height: unit * 0.12)
                }
                Text(type.rate)
                    .font(.system(size: unit * (type.terrain == nil ? 0.1 : 0.085), weight: .heavy, design: .serif))
                    .foregroundStyle(Color(hex: 0x3D2B1F))
                    .fixedSize()
            }
            // The middle of the sail, which sits above the middle of the picture.
            .offset(y: -h * 0.09)
        }
        .frame(width: w, height: h)
        .shadow(color: .black.opacity(0.28), radius: unit * 0.02, y: unit * 0.015)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(type.name)
    }

    /// The resource's colour, deep enough to read on the pale sail.
    static func ink(_ terrain: Terrain) -> Color {
        switch terrain {
        case .forest: return Color(hex: 0x4E6B2C)
        case .hills: return Color(hex: 0xA3452A)
        case .pasture: return Color(hex: 0x3E8B41)
        case .fields: return Color(hex: 0xC08A12)
        case .mountains: return Color(hex: 0x5B606B)
        case .desert: return Color(hex: 0x8A7444)
        }
    }
}

/// A tile's picture on its own, for lists and previews.
struct TileThumb: View {
    let tile: Tile
    let look: Look

    var body: some View {
        if let art = PieceArt.tile(tile, look) {
            Image(uiImage: art).resizable().interpolation(.high).scaledToFit()
        } else {
            Hexagon().fill(tile.terrain.info.face).aspectRatio(1 / 1.1547, contentMode: .fit)
        }
    }
}

/// Fine flecks soften the smooth artwork like ink on the old printed cardboard.
private struct ClassicPrintTexture: View {
    let terrain: Terrain

    var body: some View {
        Canvas { context, size in
            let seed = terrain.rawValue.unicodeScalars.reduce(UInt64(17)) { $0 &* 31 &+ UInt64($1.value) }
            for i in 0..<180 {
                let a = CGFloat((seed &+ UInt64(i) &* 2_654_435_761) % 10_007) / 10_007
                let b = CGFloat((seed &+ UInt64(i) &* 4_294_967_291 &+ 83) % 10_009) / 10_009
                let r = max(0.35, size.width * CGFloat((i % 5) + 1) / 1_100)
                let rect = CGRect(x: a * size.width, y: b * size.height, width: r, height: r * 0.75)
                let pigment = i.isMultiple(of: 3) ? Theme.chocolate.opacity(0.10) : Color.white.opacity(0.12)
                context.fill(Path(ellipseIn: rect), with: .color(pigment))
            }
        }
        .blendMode(.multiply)
        .accessibilityHidden(true)
    }
}

// MARK: The island

/// The island in its sea frame, as large as the space it is given allows.
struct BoardCanvas: View {
    let island: Island
    let look: Look
    /// The setup step being shown; `nil` shows the finished island.
    var stage: SetupStage? = nil

    var body: some View {
        BoardPicture(island: island, look: look, stage: stage, bleed: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary)
    }

    private var summary: String {
        let rows = Dictionary(grouping: Array(island.tiles.enumerated()), by: { island.geometry.cells[$0.offset].row })
        let lines = rows.keys.sorted().map { row -> String in
            let tiles = (rows[row] ?? []).map { item -> String in
                let t = item.element
                return t.number == 0 ? t.terrain.info.name : "\(t.terrain.info.name) \(t.number)"
            }
            return String(localized: "Row \(row + 1): \(tiles.joined(separator: ", "))")
        }
        return String(localized: "Island map.") + " " + lines.joined(separator: ". ")
    }
}

/// The island and its sea frame, cut out against whatever is behind it.
struct BoardPicture: View {
    let island: Island
    let look: Look
    var stage: SetupStage? = nil
    /// Let the frame's side tips run off the edges to make the island larger.
    var bleed = false
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { geo in
            let layout = BoardLayout(geometry: island.geometry, look: look, size: geo.size, bleed: bleed)
            ZStack(alignment: .topLeading) {
                SeaLayer(island: island, layout: layout)
                if look == .set3d { printedPorts(layout) } else { piers(layout) }
                tiles(layout)
                if stage == .tokens { SpiralPath(island: island, layout: layout) }
                tokens(layout)
                portChips(layout)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        // Switching looks swaps every piece at once; fading them would leave the board empty for a moment.
        .animation(nil, value: look)
    }

    // MARK: Tiles

    /// The tiles being placed now.
    private var placing: Range<Int>? {
        switch stage {
        case .tile(let i): return i..<(i + 1)
        case .row(let row):
            let cells = island.geometry.cells
            guard let first = cells.firstIndex(where: { $0.row == row }), let last = cells.lastIndex(where: { $0.row == row }) else { return nil }
            return first..<(last + 1)
        default: return nil
        }
    }

    @ViewBuilder
    private func tiles(_ layout: BoardLayout) -> some View {
        let g = island.geometry
        // Cells run row by row from the back, so later ones rightly cover earlier ones.
        ForEach(island.tiles.indices, id: \.self) { i in
            tile(island.tiles[i], layout)
                .opacity(placing.map { i >= $0.upperBound ? 0.2 : 1 } ?? 1)
                .position(layout.point(g.cells[i].cx, g.cells[i].cy))
        }
        ForEach((placing ?? 0..<0).filter(g.cells.indices.contains), id: \.self) { i in
            // Around the frame's rim, which stands 8.9 mm tall.
            Hexagon()
                .stroke(Theme.highlight, style: StrokeStyle(lineWidth: 3.5, lineJoin: .round))
                // The cardboard pieces are light themselves.
                .background { if look == .classic { Hexagon().stroke(Theme.chocolate, lineWidth: 7) } }
                .frame(width: layout.unit, height: layout.unit * 1.1547 * layout.squash)
                .shadow(color: Theme.highlight.opacity(0.9), radius: 5)
                .position(layout.point(g.cells[i].cx, g.cells[i].cy, height: 8.9 * BoardLayout.mm))
        }
    }

    @ViewBuilder
    private func tile(_ tile: Tile, _ layout: BoardLayout) -> some View {
        let u = layout.unit
        switch look {
        case .set3d:
            if let art = PieceArt.tile(tile, look, pixels: u * 84 * BoardLayout.mm * displayScale) {
                // Each picture shows 84 × 110 mm around the middle of the tile's frame.
                Image(uiImage: art)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: u * 84 * BoardLayout.mm, height: u * 110 * BoardLayout.mm)
            } else {
                Hexagon().fill(tile.terrain.info.face)
                    .overlay(Hexagon().stroke(Theme.chocolate, lineWidth: u * 0.08))
                    .frame(width: u * 0.92, height: u * 0.92 * 1.1547 * layout.squash)
            }
        case .classic:
            if let art = PieceArt.tile(tile, look) {
                ZStack {
                    Image(uiImage: art)
                        .resizable()
                        .interpolation(.high)
                    ClassicPrintTexture(terrain: tile.terrain)
                }
                .frame(width: u * 0.985, height: u * 0.985 * 1.1547)
                .clipShape(Hexagon())
                .shadow(color: Theme.chocolate.opacity(0.28), radius: u * 0.045, y: u * 0.035)
            } else {
                Hexagon().fill(Theme.classicSand)
                    .overlay(Hexagon().fill(tile.terrain.info.face).padding(u * 0.07))
                    .frame(width: u * 0.985, height: u * 0.985 * 1.1547)
            }
        }
    }

    // MARK: Tokens

    @ViewBuilder
    private func tokens(_ layout: BoardLayout) -> some View {
        // During the tile steps the tokens are still in the box.
        if placing == nil {
            let g = island.geometry
            ForEach(island.tiles.indices, id: \.self) { i in
                let tile = island.tiles[i]
                if tile.number != 0 {
                    Group {
                        if look == .set3d {
                            // A little larger than life, so the numbers stay readable.
                            PrintedToken(number: tile.number, width: layout.unit * 0.44)
                        } else {
                            NumberToken(number: tile.number, size: layout.unit * 0.42)
                                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                        }
                    }
                    .position(layout.token(g.cells[i]))
                }
            }
        }
    }

    // MARK: Ports

    private var portsDimmed: Bool { stage != nil && stage != .ports }

    /// 0 when the land lies to the right of the port, then counter-clockwise in sixths.
    private func direction(_ port: BoardCore.Port) -> Int {
        let degrees = atan2(-port.dy, port.dx) * 180 / .pi
        return ((Int((degrees / 60).rounded()) % 6) + 6) % 6
    }

    /// The printed port pieces: wedges whose wide side lies along the coast.
    @ViewBuilder
    private func printedPorts(_ layout: BoardLayout) -> some View {
        let u = layout.unit
        let ports = island.ports.sorted { $0.y + $0.dy < $1.y + $1.dy }
        ForEach(ports.indices, id: \.self) { i in
            let port = ports[i]
            if let art = PieceArt.port(port.type, direction: direction(port), pixels: u * 48 * BoardLayout.mm * displayScale) {
                // Each picture shows 48 × 56 mm around the middle of the piece.
                Image(uiImage: art)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: u * 48 * BoardLayout.mm, height: u * 56 * BoardLayout.mm)
                    .opacity(portsDimmed ? 0.3 : 1)
                    .position(layout.point(port.x + port.dx * 0.34, port.y + port.dy * 0.34))
            }
        }
    }

    /// The classic look's jetties: one from each corner the port serves, running off the
    /// beach into the water and leaning a little apart, like the arms of a harbour.
    private func piers(_ layout: BoardLayout) -> some View {
        ClassicJetties(ports: island.ports, layout: layout)
            .opacity(portsDimmed ? 0.3 : 1)
    }

    @ViewBuilder
    private func portChips(_ layout: BoardLayout) -> some View {
        let u = layout.unit
        ForEach(island.ports.indices, id: \.self) { i in
            let port = island.ports[i]
            if look == .set3d {
                let spot = layout.point(port.x + port.dx * 0.3, port.y + port.dy * 0.3, height: 14 * BoardLayout.mm)
                PortChip(type: port.type, size: u * 0.42)
                    .background {
                        if stage == .ports {
                            Circle().stroke(Theme.highlight, lineWidth: 3).padding(-4)
                                .shadow(color: Theme.highlight.opacity(0.9), radius: 4)
                        }
                    }
                    .opacity(portsDimmed ? 0.3 : 1)
                    .position(spot)
            } else {
                let spot = layout.point(port.x + port.dx * 0.18, port.y + port.dy * 0.18)
                ClassicPortShip(type: port.type, unit: u)
                    .overlay {
                        if stage == .ports {
                            RoundedRectangle(cornerRadius: u * 0.08, style: .continuous)
                                .stroke(Theme.highlight, lineWidth: 2.5)
                                .padding(-3)
                                .shadow(color: Theme.highlight.opacity(0.9), radius: 4)
                        }
                    }
                    .opacity(portsDimmed ? 0.3 : 1)
                    .position(spot)
            }
        }
    }
}

/// The sea frame: a board cut to the island's outline, with the water drawn on it.
private struct SeaLayer: View {
    let island: Island
    let layout: BoardLayout

    var body: some View {
        Canvas { context, _ in
            let g = island.geometry
            let u = layout.unit
            let rowStep = 0.866025, half = 1.1547 / 2
            let hexSize = CGSize(width: u, height: u * 1.1547 * layout.squash)
            func hexagon(_ x: Double, _ y: Double, scale: CGFloat = 1) -> Path {
                let c = layout.point(x, y)
                return Hexagon().path(in: CGRect(x: c.x - hexSize.width * scale / 2, y: c.y - hexSize.height * scale / 2,
                                                 width: hexSize.width * scale, height: hexSize.height * scale))
            }
            let frame = layout.framePath
            let bounds = frame.boundingRect

            // Every spot of the hexagon grid under the frame that is not land.
            let land = Set(g.cells.map { "\(Int(($0.cx * 2).rounded()))/\($0.row)" })
            let first = g.cells.first.map { $0.cx } ?? 0.5
            let left = Double((bounds.minX - layout.origin.x) / u), right = Double((bounds.maxX - layout.origin.x) / u)
            let top = Double((bounds.minY - layout.origin.y) / (u * layout.squash)), bottom = Double((bounds.maxY - layout.origin.y) / (u * layout.squash))
            var sea: [(x: Double, y: Double, odd: Bool)] = []
            for row in Int(((top - half) / rowStep).rounded(.down)) - 1...Int(((bottom - half) / rowStep).rounded(.up)) + 1 {
                let shift = first + (row % 2 == 0 ? 0 : 0.5)
                for column in Int((left - shift).rounded(.down)) - 1...Int((right - shift).rounded(.up)) + 1 {
                    let x = shift + Double(column)
                    if row >= 0 && land.contains("\(Int((x * 2).rounded()))/\(row)") { continue }
                    sea.append((x, Double(row) * rowStep + half, (row + column) % 2 != 0))
                }
            }

            var waves = Path()
            for spot in sea {
                let c = layout.point(spot.x, spot.y)
                for (dx, dy) in [(-0.24, spot.odd ? 0.12 : -0.1), (0.06, spot.odd ? -0.08 : 0.14)] {
                    let start = CGPoint(x: c.x + dx * u, y: c.y + dy * u * layout.squash)
                    let step = u * 0.06
                    waves.move(to: start)
                    waves.addQuadCurve(to: CGPoint(x: start.x + step, y: start.y), control: CGPoint(x: start.x + step / 2, y: start.y - step * 0.6))
                    waves.addQuadCurve(to: CGPoint(x: start.x + step * 2, y: start.y), control: CGPoint(x: start.x + step * 1.5, y: start.y + step * 0.6))
                    waves.addQuadCurve(to: CGPoint(x: start.x + step * 3, y: start.y), control: CGPoint(x: start.x + step * 2.5, y: start.y - step * 0.6))
                }
            }
            let waveStyle = StrokeStyle(lineWidth: max(1, u * 0.022), lineCap: .round)
            let rounded = StrokeStyle(lineWidth: u * 0.05, lineJoin: .round)
            let thickness = u * (layout.look == .set3d ? 0.07 : 0.025)

            // The board's shadow on the table, and its edge.
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: u * 0.09))
                layer.fill(frame.offsetBy(dx: 0, dy: thickness + u * 0.05), with: .color(Theme.chocolate.opacity(0.35)))
            }
            let edge: Color = layout.look == .set3d ? Color(hex: 0x021627) : Color(hex: 0x174C80)
            context.fill(frame.offsetBy(dx: 0, dy: thickness), with: .color(edge))
            context.stroke(frame.offsetBy(dx: 0, dy: thickness), with: .color(edge), style: rounded)

            switch layout.look {
            case .set3d:
                // The set's navy sea with its white waves.
                context.fill(frame, with: .color(Theme.navy))
                context.stroke(frame, with: .color(Theme.navy), style: rounded)
                var inside = context
                inside.clip(to: frame)
                for spot in sea {
                    inside.stroke(hexagon(spot.x, spot.y, scale: 0.975), with: .color(Color(hex: 0x1A4C7C)), lineWidth: 1)
                }
                inside.stroke(waves, with: .color(.white.opacity(0.6)), style: waveStyle)
            case .classic:
                // Painted water: a square about two tiles wide, repeated over the frame.
                let water: GraphicsContext.Shading
                if let art = PieceArt.classicSea() {
                    water = .tiledImage(Image(uiImage: art), origin: layout.origin, scale: u * 2.1 / max(1, art.size.width))
                } else {
                    water = .linearGradient(Gradient(colors: [Color(hex: 0x3F8DCB), Color(hex: 0x2470B4)]),
                                            startPoint: CGPoint(x: bounds.minX, y: bounds.minY), endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY))
                }
                context.fill(frame, with: water)
                context.stroke(frame, with: water, style: rounded)
                var inside = context
                inside.clip(to: frame)
                ClassicShore(island: island, layout: layout).draw(in: &inside, hexagon: { hexagon($0, $1, scale: $2) })
            }
        }
        .accessibilityHidden(true)
    }
}

/// The path the number tokens follow, from token A at a corner inwards.
private struct SpiralPath: View {
    let island: Island
    let layout: BoardLayout

    var body: some View {
        let points = island.tokenCells.map { layout.token(island.geometry.cells[$0]) }
        let u = layout.unit
        ZStack(alignment: .topLeading) {
            line(points).stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: u * 0.11, lineCap: .round, lineJoin: .round))
            line(points).stroke(Theme.highlight, style: StrokeStyle(lineWidth: u * 0.06, lineCap: .round, lineJoin: .round))
            arrows(points, size: u * 0.13).fill(Theme.highlight)
            if let first = points.first, let last = points.last, let firstCell = island.tokenCells.first, let lastCell = island.tokenCells.last {
                flag(island.tiles[firstCell].letter).position(x: first.x - u * 0.27, y: first.y - u * 0.25)
                flag(island.tiles[lastCell].letter).position(x: last.x + u * 0.27, y: last.y - u * 0.25)
            }
        }
        .accessibilityHidden(true)
    }

    private func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }

    /// An arrowhead half way along each stretch.
    private func arrows(_ points: [CGPoint], size: CGFloat) -> Path {
        var path = Path()
        for (a, b) in zip(points, points.dropFirst()) {
            let length = hypot(b.x - a.x, b.y - a.y)
            guard length > 1 else { continue }
            let dx = (b.x - a.x) / length, dy = (b.y - a.y) / length
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            path.move(to: CGPoint(x: mid.x + dx * size, y: mid.y + dy * size))
            path.addLine(to: CGPoint(x: mid.x - dx * size * 0.6 - dy * size * 0.8, y: mid.y - dy * size * 0.6 + dx * size * 0.8))
            path.addLine(to: CGPoint(x: mid.x - dx * size * 0.6 + dy * size * 0.8, y: mid.y - dy * size * 0.6 - dx * size * 0.8))
            path.closeSubpath()
        }
        return path
    }

    private func flag(_ letter: String) -> some View {
        Text(letter)
            .font(.system(size: max(9, layout.unit * 0.2), weight: .heavy))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, layout.unit * 0.08)
            .frame(minWidth: layout.unit * 0.32, minHeight: layout.unit * 0.32)
            .background(Theme.highlight, in: Capsule())
            .overlay(Capsule().strokeBorder(.black.opacity(0.35), lineWidth: 1))
            .fixedSize()
    }
}

/// A small flat picture of an island, for memory cards.
struct MiniBoard: View {
    let config: IslandConfig
    var padding: CGFloat = 14

    var body: some View {
        Canvas { context, size in
            let island = IslandStore.shared.island(for: config)
            let g = island.geometry
            let f = min((size.width - padding * 2) / g.width, (size.height - padding * 2) / g.height)
            guard f > 0 else { return }
            let tw = f * 0.93, th = f * 1.1547 * 0.93
            let ox = (size.width - g.width * f) / 2, oy = (size.height - g.height * f) / 2
            for (i, tile) in island.tiles.enumerated() {
                let cell = g.cells[i]
                let rect = CGRect(x: ox + cell.cx * f - tw / 2, y: oy + cell.cy * f - th / 2, width: tw, height: th)
                context.fill(Hexagon().path(in: rect), with: .color(tile.terrain.info.face))
            }
        }
        .background(Theme.navy)
        .accessibilityHidden(true)
    }
}
