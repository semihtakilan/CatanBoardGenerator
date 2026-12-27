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
        rows.map { keys in keys.map { Harmonies.Row(rawValue: $0)?.title ?? Cascadia.Row(rawValue: $0)?.title ?? Yazboz.title(piece: $0) ?? $0 } }
    }
}

/// One player's score sheet for Harmonies, on one screen: a tile for every kind of piece
/// on their board, tapped once for each one, and a row of numbers for their animal cards.
struct HarmoniesSheetView: View {
    @EnvironmentObject private var store: HarmoniesStore
    @Environment(\.dismiss) private var dismiss
    @State private var seat: Int
    @State private var sheet: Harmonies.Sheet
    /// The sheet as this seat was opened, to tell whether anything was tapped.
    @State private var opened: Harmonies.Sheet
    @State private var askLeave = false
    @State private var askOther = false
    @State private var otherText = ""

    init(seat: Int, sheet: Harmonies.Sheet?) {
        _seat = State(initialValue: seat)
        _sheet = State(initialValue: sheet ?? Harmonies.Sheet())
        _opened = State(initialValue: sheet ?? Harmonies.Sheet())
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

    private static let most = 30
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    /// Fewer to a row on a narrow phone, so that each is as wide as a fingertip.
    private let numbers = Array(repeating: GridItem(.flexible(), spacing: 0), count: UIScreen.main.bounds.width < 390 ? 6 : 8)

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    total
                    tiles
                    Text("A mountain must touch another mountain. A field is two or more yellow together. A building needs 3 different colours around it.")
                        .type(12)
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
        // The whole sheet stays on one screen.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: sheet)
        .keepsWhatWasTapped(sheet != opened, by: name, asks: $askLeave) { dismiss() }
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
                    .display(18)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text(side == .river ? "Side A · river" : "Side B · islands")
                    .type(12, .medium)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 92)
            HStack {
                Button("Cancel") {
                    if sheet != opened { askLeave = true } else { dismiss() }
                }
                    .buttonStyle(SmallButtonStyle(wide: false))
                Spacer()
                Button("Save") { keep(); dismiss() }
                    .buttonStyle(SmallButtonStyle(strong: true, wide: false))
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
        return HStack(spacing: 14) {
            Text(verbatim: "\(points)")
                .display(40)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: points)
                .frame(width: 78)
                .accessibilityLabel("\(points) points")
                .accessibilityIdentifier("sheet.points")
            HandCut(radius: 1, seed: 3, wobble: 0.4)
                .fill(Theme.cardLine.opacity(0.35))
                .frame(width: 2, height: 38)
            Text(verbatim: lines.isEmpty ? String(localized: "Tap the tokens on the board; the sheet adds them up.") : lines)
                .type(13, .medium)
                .foregroundStyle(Theme.soft)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("sheet.lines")
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .padding(.horizontal, 12)
        .card(radius: 18)
    }

    /// The pieces: trees in the first row, mountains in the second, the rest in the third.
    private var tiles: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            tile(String(localized: "Bush"), points: Harmonies.bush, piece: "HarmoniesBush", value: $sheet.bushes, id: "bushes")
            tile(String(localized: "Tree"), points: Harmonies.tree, piece: "HarmoniesTree", value: $sheet.trees, id: "trees")
            tile(String(localized: "Tall tree"), points: Harmonies.tallTree, piece: "HarmoniesTallTree", value: $sheet.tallTrees, id: "tallTrees")
            ForEach(0..<3, id: \.self) { height in
                tile(String(localized: "Mountain of \(height + 1)"), points: Harmonies.mountain[height],
                     piece: "HarmoniesMountain\(height + 1)", value: $sheet.mountains[height], id: "mountain\(height + 1)")
            }
            tile(String(localized: "Field group"), points: Harmonies.field, piece: "HarmoniesField", value: $sheet.fields, id: "fields")
            tile(String(localized: "Building"), points: Harmonies.building, piece: "HarmoniesBuilding", value: $sheet.buildings, id: "buildings")
            if side == .river {
                // A river is worth what its length says, not so much a token.
                tile(String(localized: "River"),
                     caption: sheet.water == 0 ? String(localized: "count the longest") : String(localized: "\(Harmonies.river(sheet.water)) points"),
                     piece: "HarmoniesRiver", value: $sheet.water, id: "water")
            } else {
                tile(String(localized: "Island"), points: Harmonies.island, piece: "HarmoniesIsland", value: $sheet.water, id: "water")
            }
        }
    }

    private func tile(_ title: String, points: Int, piece: String, value: Binding<Int>, id: String) -> some View {
        tile(title, caption: String(localized: "\(points) points"), piece: piece, value: value, id: id)
    }

    /// A kind of piece: the stack as it stands on the board, how many there are, and what
    /// one is worth. A tap anywhere adds one; the small minus takes one back.
    private func tile(_ title: String, caption: String, piece: String, value: Binding<Int>, id: String) -> some View {
        let count = value.wrappedValue
        return Button {
            if count < Self.most { value.wrappedValue += 1 }
        } label: {
            VStack(spacing: 2) {
                // As drawn, so that every token on the sheet is the same size.
                Image(piece)
                    .interpolation(.high)
                    .frame(height: 51, alignment: .bottom)
                Text(verbatim: title)
                    .type(13, .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: caption)
                    .type(11)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .padding(.top, 5)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Text(verbatim: "\(count)")
                        .display(17)
                        .monospacedDigit()
                        .foregroundStyle(Theme.onAccent)
                        .contentTransition(.numericText())
                        .frame(minWidth: 28, minHeight: 28)
                        .background(PrintPlate(face: Theme.accent, side: Theme.accentDeep, depth: 2, radius: 14, line: 1.6, seed: 5))
                        .padding(5)
                }
            }
            .card(face: count > 0 ? Theme.selected : Theme.card, ink: count > 0 ? Theme.accent : Theme.cardLine, line: count > 0 ? 2.4 : 1.6)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(verbatim: "\(title): \(count)"))
        .accessibilityHint("Tap to add one.")
        .accessibilityIdentifier("\(id).plus")
        .overlay(alignment: .topLeading) {
            if count > 0 {
                Button {
                    value.wrappedValue -= 1
                } label: {
                    PrintDisc(icon: .minus, size: 28, face: Theme.card, side: Theme.edge, tint: Theme.accent)
                        .padding(5)
                        .frame(width: 42, height: 42, alignment: .topLeading)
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
            HStack(spacing: 8) {
                Image("HarmoniesCard")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Animal cards").sectionLabel()
                    Text("Tap the number on each card's highest emptied space.")
                        .type(12)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: numbers, spacing: 0) {
                    ForEach(Harmonies.cardValues, id: \.self) { points in
                        Button {
                            sheet.cards.append(points)
                        } label: {
                            Text(verbatim: "\(points)")
                                .type(16, .bold)
                                .monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(PrintPlate(face: Theme.well, side: Theme.edge, depth: 2.5, radius: 9, line: 1.5, ink: Theme.cardLine, seed: points))
                                // The space between two numbers belongs to them.
                                .padding(.horizontal, 3)
                                .padding(.vertical, 4.5)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("Add a card worth \(points)")
                        .accessibilityIdentifier("card.pick.\(points)")
                    }
                }
                .padding(.horizontal, -3)
                .padding(.vertical, -4.5)
                FlowRow(spacing: 8) {
                    ForEach(Array(sheet.cards.enumerated()), id: \.offset) { index, points in
                        Button {
                            sheet.cards.remove(at: index)
                        } label: {
                            HStack(spacing: 5) {
                                Text(verbatim: "\(points)")
                                    .type(15, .bold)
                                    .monospacedDigit()
                                PrintIcon(.cross, size: 11)
                            }
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(PrintPlate(face: Theme.accent, side: Theme.accentDeep, depth: 2.5, radius: 10, line: 1.6, seed: 61 + index))
                            .contentShape(Rectangle().inset(by: -5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove the card worth \(points)")
                        .accessibilityIdentifier("card.\(index)")
                    }
                    Button {
                        otherText = ""
                        askOther = true
                    } label: {
                        PrintLabel("Another number", icon: .plus, size: 12)
                            .type(13, .semibold)
                            .foregroundStyle(Theme.soft)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .emptyPlace(radius: 10)
                            .contentShape(Rectangle().inset(by: -5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("card.other")
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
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
                Button("Save") { keep(); dismiss() }
                    .accessibilityIdentifier("sheet.done")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Theme.bg)
    }

    private func keep() {
        store.set(sheet, for: seat)
    }

    private func move(to other: Int) {
        seat = other
        sheet = store.game?.sheets[other] ?? Harmonies.Sheet()
        opened = sheet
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
