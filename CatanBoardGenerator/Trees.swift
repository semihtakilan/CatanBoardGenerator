import SwiftUI
import BoardCore

/// The place where the memories hang: two old trees, the lines between them, and the pegs
/// and lanterns on the lines. Everything is measured for a screen 390 points wide; `unit`
/// is how much larger the real one is.

// MARK: - Rope

/// A drawn rope, and how low it hangs at every point under what is pegged to it.
struct Rope {
    let picture: String
    let height: CGFloat
    /// How far the middle of the rope hangs below its ends, every 13 points from the left edge.
    private let sags: [CGFloat]
    /// The middle of the rope's ends, below the top of its picture.
    static let lead: CGFloat = 26.0 / 3.0

    private init(picture: String, height: CGFloat, sags: [CGFloat]) {
        self.picture = picture
        self.height = height
        self.sags = sags
    }

    func sag(at x: CGFloat) -> CGFloat {
        let place = min(max(x / 13, 0), CGFloat(sags.count - 1)), left = min(Int(place), sags.count - 2)
        return sags[left] + (sags[left + 1] - sags[left]) * (place - CGFloat(left))
    }

    /// How much it falls (or rises) per point, just there.
    func slope(at x: CGFloat) -> CGFloat { (sag(at: x + 6) - sag(at: x - 6)) / 12 }

    static let main = Rope(picture: "WorldRopeMain", height: 46.7, sags: [
        0, 0, 2.3, 5.2, 8.1, 10.8, 13.5, 16, 17.7, 18.3, 18.8, 19.2, 19.6, 19.8, 19.9, 20, 19.9, 19.8, 19.6, 19.2, 18.8, 18.3, 17.7, 16, 13.5, 10.8, 8.1, 5.2, 2.3, 0, 0,
    ])
    static let oneLeft = Rope(picture: "WorldRopeOneLeft", height: 41.7, sags: [
        0, 0, 0, 0, 1, 3.7, 6.2, 7.9, 9.2, 10.3, 11.3, 12.3, 13.1, 13.8, 14.4, 14.9, 14.4, 13.6, 12.7, 11.7, 10.6, 9.4, 8.1, 6.6, 4.8, 2.9, 0.9, 0, 0, 0, 0,
    ])
    static let oneRight = Rope(picture: "WorldRopeOneRight", height: 41.7, sags: [
        0, 0, 0, 0, 0.8, 2.8, 4.7, 6.5, 8, 9.3, 10.6, 11.7, 12.7, 13.6, 14.4, 14.9, 14.5, 13.9, 13.2, 12.3, 11.4, 10.4, 9.3, 8.1, 6.4, 3.9, 1.2, 0, 0, 0, 0,
    ])
    static let two = Rope(picture: "WorldRopeTwo", height: 37.0, sags: [
        0, 0, 0, 0, 0.7, 2.6, 4.3, 5.5, 6.6, 7.6, 8.5, 9.4, 10.1, 10.4, 10.5, 10.5, 10.5, 10.3, 10.2, 9.5, 8.6, 7.7, 6.6, 5.6, 4.4, 2.7, 0.9, 0, 0, 0, 0,
    ])
    static let three = Rope(picture: "WorldRopeThree", height: 39.7, sags: [
        0, 0, 0, 0, 0.8, 3, 5, 6.9, 8, 9, 9.9, 10.7, 11.4, 12, 12.6, 12.9, 12.6, 12.1, 11.4, 10.8, 10, 9.1, 8.1, 7, 5.1, 3.1, 1, 0, 0, 0, 0,
    ])
    static let bare = Rope(picture: "WorldRopeBare", height: 48.7, sags: [
        0, 0, 0, 0, 1.4, 5, 8.2, 11.1, 13.6, 15.8, 17.7, 19.2, 20.4, 21.3, 21.8, 22, 21.8, 21.4, 20.5, 19.4, 17.9, 16, 13.8, 11.3, 8.5, 5.3, 1.7, 0, 0, 0, 0,
    ])
}

/// A rope across the screen, its ends at the height this view stands at. Between the trunks
/// it is tied to them; the top one runs into the leaves.
struct RopeLine: View {
    let rope: Rope
    let unit: CGFloat
    var tied = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(rope.picture)
                .resizable()
                .frame(width: 390 * unit, height: rope.height * unit)
                .dusk(0.62)
                .shadow(color: Color(hex: 0x231206, opacity: 0.36), radius: 1, y: 2)
                .offset(y: -Rope.lead * unit)
            if tied {
                knot("WorldKnotLeft", x: 7, height: 36.3)
                knot("WorldKnotRight", x: 337, height: 34)
            }
        }
        .frame(width: 390 * unit, height: 1, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func knot(_ picture: String, x: CGFloat, height: CGFloat) -> some View {
        Image(picture)
            .resizable()
            .interpolation(.high)
            .frame(width: 47 * unit, height: height * unit)
            .dusk(0.6)
            .shadow(color: Color(hex: 0x231206, opacity: 0.5), radius: 1, y: 1.5)
            .offset(x: x * unit, y: -12 * unit)
    }
}

/// A clothes-peg on a rope: two thirds of it stand above the line, its jaws hold the paper.
struct Peg: View {
    let rope: Rope
    let x: CGFloat
    let height: CGFloat
    /// Which peg it is: they differ a little in wood and in how straight they sit.
    let number: Int
    let unit: CGFloat

    var body: some View {
        let kind = [1, 2, 3, 2, 1][number % 5]
        let width = height / [4.014, 3.957, 3.81][kind - 1]
        Image("WorldPeg\(kind)")
            .resizable()
            .interpolation(.high)
            .frame(width: width * unit, height: height * unit)
            .dusk(0.7)
            .rotationEffect(.degrees(rope.slope(at: x) * 40 + [-2.5, 1.8, -1, 3, -1.6][number % 5]), anchor: UnitPoint(x: 0.5, y: 0.71))
            .shadow(color: Color(hex: 0x231206, opacity: 0.5), radius: 1, x: 1.4, y: 1.8)
            .offset(x: (x - width / 2) * unit, y: (rope.sag(at: x) - height * 0.71) * unit)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// A paper lantern where no memory hangs yet, on the rope or on a bit of string.
struct Lantern: View {
    let rope: Rope
    let x: CGFloat
    var width: CGFloat = 34
    var drop: CGFloat = 0
    let unit: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark, top = rope.sag(at: x) + 3
        ZStack(alignment: .topLeading) {
            RadialGradient(stops: [.init(color: Color(hex: 0xFFC868, opacity: dark ? 0.62 : 0.42), location: 0),
                                   .init(color: Color(hex: 0xFFBA56, opacity: dark ? 0.2 : 0.13), location: 0.42),
                                   .init(color: Color(hex: 0xFFBA56, opacity: 0), location: 0.72)],
                           center: .center, startRadius: 0, endRadius: 86 * unit)
                .frame(width: 124 * unit, height: 124 * unit)
                .sway(every: 5) { still, phase in still.opacity(1 - 0.28 * phase) }
                .offset(x: (x - 62) * unit, y: (top + drop + width * 0.75 - 62) * unit)
            if drop > 0 {
                Rectangle()
                    .fill(Color(hex: dark ? 0x6B5334 : 0x5B3D22))
                    .frame(width: 1.4 * unit, height: (drop + 2) * unit)
                    .offset(x: (x - 0.7) * unit, y: top * unit)
            }
            Image("WorldLantern")
                .resizable()
                .interpolation(.high)
                .frame(width: width * unit, height: width * 1.23 * unit)
                .offset(x: (x - width / 2) * unit, y: (top + drop - 3) * unit)
        }
        .frame(width: 390 * unit, height: 1, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

// MARK: - Trees

/// The two trees from their tops to the moss they stand in. The trunks are drawn in
/// stretches, and each stretch begins under a line's knots, where the cut cannot be seen.
struct TwoTrees: View {
    /// Where the lines are, from the top of the page down, and where the last rope hangs.
    let lines: [CGFloat]
    let end: CGFloat
    let unit: CGFloat
    @Environment(\.colorScheme) private var scheme

    /// The treetops reach up past the page's first line, beside its title.
    private static let top: CGFloat = -57
    /// How far a stretch reaches up over the one above it.
    private static let lap: CGFloat = 26
    /// The ground, below the last rope.
    static let ground: CGFloat = 0.61655 * 390 - lap

    var body: some View {
        ZStack(alignment: .topLeading) {
            stretch("WorldTreeTops", height: 527, at: Self.top)
            ForEach(lines.indices, id: \.self) { index in
                stretch("WorldTrunks", height: 270.1, at: lines[index] - Self.lap)
            }
            stretch("WorldTreeFoot", height: 240.5, at: end - Self.lap)
            if scheme == .dark { fireflies }
        }
        .frame(width: 390 * unit, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func stretch(_ picture: String, height: CGFloat, at y: CGFloat) -> some View {
        Image(picture)
            .resizable()
            .interpolation(.high)
            .frame(width: 390 * unit, height: height * unit)
            .offset(y: y * unit)
    }

    /// At night: one near every line, now here and now there.
    private var fireflies: some View {
        ForEach((lines + [end]).indices, id: \.self) { index in
            let spots: [CGPoint] = [CGPoint(x: 62, y: 190), CGPoint(x: 330, y: 176), CGPoint(x: 192, y: 186), CGPoint(x: 300, y: 184), CGPoint(x: 92, y: 180)]
            let spot = spots[index % spots.count], y = (index < lines.count ? lines[index] : end - 60) + spot.y
            RadialGradient(colors: [Color(hex: 0xFFE28C, opacity: 0.95), Color(hex: 0xFFD66E, opacity: 0.3), Color(hex: 0xFFD66E, opacity: 0)],
                           center: .center, startRadius: 0, endRadius: 7)
                .frame(width: 14, height: 14)
                .sway(every: 3.4 + Double(index % 3)) { still, phase in still.opacity(1 - 0.85 * phase) }
                .offset(x: spot.x * unit, y: y * unit)
        }
    }
}
