import SwiftUI
import BoardCore

extension Harmonies.Row {
    /// The line's name on the sheet and in the table of a memory.
    var title: String {
        switch self {
        case .trees: return String(localized: "Trees")
        // "Mountains" and "Fields" alone already name the island's land, in the singular in Turkish.
        case .mountains: return String(localized: "harmonies.mountains", defaultValue: "Mountains")
        case .fields: return String(localized: "harmonies.fields", defaultValue: "Fields")
        case .buildings: return String(localized: "Buildings")
        case .water: return String(localized: "Water")
        case .animals: return String(localized: "Animals")
        }
    }
}

extension Scoreboard {
    /// The names of the lines, for a game scored line by line and not in rounds.
    var rowTitles: [String]? {
        rows.map { keys in keys.map { Harmonies.Row(rawValue: $0)?.title ?? $0 } }
    }
}

/// One player's score sheet for Harmonies, on one screen: a tile for every kind of piece
/// on their board, tapped once for each one, and a row of numbers for their animal cards.
struct HarmoniesSheetView: View {
    @EnvironmentObject private var store: HarmoniesStore
    @Environment(\.dismiss) private var dismiss
    @State private var seat: Int
    @State private var sheet: Harmonies.Sheet
    @State private var askOther = false
    @State private var otherText = ""

    init(seat: Int, sheet: Harmonies.Sheet?) {
        _seat = State(initialValue: seat)
        _sheet = State(initialValue: sheet ?? Harmonies.Sheet())
    }

    private var players: [String] { store.game?.players ?? [] }
    private var side: Harmonies.Side { store.game?.side ?? .river }
    private var name: String { players.indices.contains(seat) ? players[seat] : "" }

    /// The next seat round the table that has no sheet yet.
    private var next: Int? {
        guard let game = store.game else { return nil }
        let count = game.players.count
        return (1..<max(count, 1)).map { (seat + $0) % count }.first { game.sheets[$0] == nil }
    }

    // The tokens' colours, as the game's pieces have them.
    private static let green = Theme.grass, brown = Theme.chocolate, grey = Theme.stone
    private static let yellow = Theme.wheat, red = Theme.brick, blue = Theme.classicSea

    private static let most = 30
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let numbers = Array(repeating: GridItem(.flexible(), spacing: 6), count: 8)

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    total
                    tiles
                    Text("A mountain must touch another mountain. A field is two or more yellow together. A building needs 3 different colours around it.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    cards
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            footer
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .alert("Another number", isPresented: $askOther) {
            TextField("A card's points", text: $otherText)
                .keyboardType(.numberPad)
            Button("Add") { addOther() }
            Button("Cancel", role: .cancel) { otherText = "" }
        } message: {
            Text("For a spirit card, or a number that is not listed.")
        }
    }

    // MARK: Parts

    private var header: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(name)
                    .font(.display(18))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text(side == .river ? "Side A · river" : "Side B · islands")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 80)
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                Spacer()
                Button("Done") { keep(); dismiss() }
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("sheet.close")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 2)
    }

    /// The sheet's points, and the lines they come from.
    private var total: some View {
        let points = sheet.total(side: side)
        let lines = Harmonies.Row.allCases
            .map { (row: $0, points: sheet.points($0, side: side)) }
            .filter { $0.points != 0 }
            .map { "\($0.row.title) \($0.points)" }
            .joined(separator: " · ")
        return VStack(spacing: 0) {
            Text(verbatim: "\(points)")
                .font(.display(40))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: points)
                .accessibilityLabel("\(points) points")
                .accessibilityIdentifier("sheet.points")
            Text(verbatim: lines.isEmpty ? String(localized: "Tap the tokens on the board; the sheet adds them up.") : lines)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 32)
                .accessibilityIdentifier("sheet.lines")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
        .padding(.bottom, 6)
        .padding(.horizontal, 12)
        .card(radius: 20)
    }

    /// The pieces: trees in the first row, mountains in the second, the rest in the third.
    private var tiles: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            tile(String(localized: "Bush"), points: Harmonies.bush, tokens: [Self.green], value: $sheet.bushes, id: "bushes")
            tile(String(localized: "Tree"), points: Harmonies.tree, tokens: [Self.brown, Self.green], value: $sheet.trees, id: "trees")
            tile(String(localized: "Tall tree"), points: Harmonies.tallTree, tokens: [Self.brown, Self.brown, Self.green], value: $sheet.tallTrees, id: "tallTrees")
            ForEach(0..<3, id: \.self) { height in
                tile(String(localized: "Mountain of \(height + 1)"), points: Harmonies.mountain[height],
                     tokens: Array(repeating: Self.grey, count: height + 1), value: $sheet.mountains[height], id: "mountain\(height + 1)")
            }
            tile(String(localized: "Field group"), points: Harmonies.field, tokens: [Self.yellow], value: $sheet.fields, id: "fields")
            tile(String(localized: "Building"), points: Harmonies.building, tokens: [Self.grey, Self.red], value: $sheet.buildings, id: "buildings")
            if side == .river {
                // A river is worth what its length says, not so much a token.
                tile(String(localized: "River"),
                     caption: sheet.water == 0 ? String(localized: "count the longest") : String(localized: "\(Harmonies.river(sheet.water)) points"),
                     tokens: [Self.blue], value: $sheet.water, id: "water")
            } else {
                tile(String(localized: "Island"), points: Harmonies.island, tokens: [Self.blue], value: $sheet.water, id: "water")
            }
        }
    }

    private func tile(_ title: String, points: Int, tokens: [Color], value: Binding<Int>, id: String) -> some View {
        tile(title, caption: String(localized: "\(points) points"), tokens: tokens, value: value, id: id)
    }

    /// A kind of piece: the stack as it stands on the board, how many there are, and what
    /// one is worth. A tap anywhere adds one; the small minus takes one back.
    private func tile(_ title: String, caption: String, tokens: [Color], value: Binding<Int>, id: String) -> some View {
        let count = value.wrappedValue
        return Button {
            if count < Self.most { value.wrappedValue += 1 }
        } label: {
            VStack(spacing: 3) {
                TokenStack(colors: tokens, size: 28)
                    .frame(width: 30, height: 36)
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: caption)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 78)
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Text(verbatim: "\(count)")
                        .font(.display(22))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                        .contentTransition(.numericText())
                        .padding(.top, 6)
                        .padding(.trailing, 10)
                }
            }
            .card()
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(count > 0 ? Theme.accent : .clear, lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel(Text(verbatim: "\(title): \(count)"))
        .accessibilityHint("Tap to add one.")
        .accessibilityIdentifier("\(id).plus")
        .overlay(alignment: .topLeading) {
            if count > 0 {
                Button {
                    value.wrappedValue -= 1
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 28, height: 28)
                        .background(Theme.well, in: Circle())
                        .frame(width: 42, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: String(localized: "One fewer: \(title)")))
                .accessibilityIdentifier("\(id).minus")
            }
        }
        .animation(.snappy(duration: 0.15), value: count)
    }

    /// The animal cards: every number a card can show is one tap, and each tap is a card.
    private var cards: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Animal cards").sectionLabel()
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: numbers, spacing: 6) {
                    ForEach(Harmonies.cardValues, id: \.self) { points in
                        Button {
                            sheet.cards.append(points)
                        } label: {
                            Text(verbatim: "\(points)")
                                .font(.system(size: 16, weight: .bold))
                                .monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(Theme.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityLabel("Add a card worth \(points)")
                        .accessibilityIdentifier("card.pick.\(points)")
                    }
                }
                FlowRow(spacing: 8) {
                    ForEach(Array(sheet.cards.enumerated()), id: \.offset) { index, points in
                        Button {
                            sheet.cards.remove(at: index)
                        } label: {
                            HStack(spacing: 5) {
                                Text(verbatim: "\(points)")
                                    .font(.system(size: 15, weight: .bold))
                                    .monospacedDigit()
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .opacity(0.8)
                            }
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(Theme.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove the card worth \(points)")
                        .accessibilityIdentifier("card.\(index)")
                    }
                    Button {
                        otherText = ""
                        askOther = true
                    } label: {
                        Label("Another number", systemImage: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.soft)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .overlay(Capsule().strokeBorder(Theme.edge, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("card.other")
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            Text("Tap the number on each card's highest emptied space.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A number typed for a card that the row of numbers does not offer.
    private func addOther() {
        defer { otherText = "" }
        guard let points = Int(otherText.trimmingCharacters(in: .whitespaces)), (0...99).contains(points) else { return }
        sheet.cards.append(points)
    }

    /// On to the next player, or back to the table when every sheet is in.
    private var footer: some View {
        Group {
            if let next, players.indices.contains(next) {
                Button("Next: \(players[next])") { keep(); move(to: next) }
                    .accessibilityIdentifier("sheet.next")
            } else {
                Button("Done") { keep(); dismiss() }
                    .accessibilityIdentifier("sheet.done")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Theme.bg)
    }

    private func keep() {
        store.set(sheet, for: seat)
    }

    private func move(to other: Int) {
        seat = other
        sheet = store.game?.sheets[other] ?? Harmonies.Sheet()
    }
}

/// A tile that gives a little under the finger, so every tap is felt to have counted.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

/// Round tokens stacked as on the board: the first colour at the bottom.
struct TokenStack: View {
    let colors: [Color]
    var size: CGFloat = 26

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(Array(colors.enumerated()), id: \.offset) { level, color in
                ZStack(alignment: .top) {
                    // The token's side, a shade darker, and its top face.
                    Capsule().fill(color).brightness(-0.14)
                        .frame(width: size, height: size * 0.62)
                    Ellipse().fill(color)
                        .frame(width: size, height: size * 0.44)
                        .overlay(Ellipse().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                }
                .offset(y: -CGFloat(level) * size * 0.3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

/// Lays its children out in rows, wrapping to the next row when one is full.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
