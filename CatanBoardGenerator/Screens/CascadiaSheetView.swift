import SwiftUI
import BoardCore

extension Cascadia {
    /// What a card asks to be counted.
    static func explain(_ animal: Animal, _ card: Card) -> String {
        switch (animal, card) {
        case (_, .family), (_, .intermediate): return String(localized: "Tap once for each group, by its size.")
        case (.bear, .a): return String(localized: "Count the pairs: groups of exactly two.")
        case (.bear, .b): return String(localized: "Tap once for each group of exactly three.")
        case (.bear, .c): return String(localized: "Tap once for each group, by its size. All three sizes earn 3 more.")
        case (.bear, .d): return String(localized: "Tap once for each group, by its size.")
        case (.elk, .a): return String(localized: "Tap once for each straight line, by its length.")
        case (.elk, .b): return String(localized: "Tap once for each shape on the card, by its size.")
        case (.elk, .c): return String(localized: "Tap once for each group, by its size.")
        case (.elk, .d): return String(localized: "Tap once for each ring around a space, by its elk.")
        case (.salmon, .a), (.salmon, .b), (.salmon, .c): return String(localized: "Tap once for each run, by its length.")
        case (.salmon, .d): return String(localized: "Runs of three or more: count their salmon and every animal beside them.")
        case (.hawk, .a): return String(localized: "Count the hawks with no hawk beside them.")
        case (.hawk, .b): return String(localized: "Count the hawks with none beside them that see another.")
        case (.hawk, .c): return String(localized: "Count the lines of sight between two hawks.")
        case (.hawk, .d): return String(localized: "Tap once for each pair in sight, by the kinds of animals between.")
        case (.fox, .a): return String(localized: "Tap once for each fox, by the kinds of animals around it.")
        case (.fox, .b): return String(localized: "Tap once for each fox, by the pairs of a kind around it.")
        case (.fox, .c): return String(localized: "Tap once for each fox, by the most animals of one kind around it.")
        case (.fox, .d): return String(localized: "Tap once for each pair of foxes, by the pairs of a kind around them.")
        }
    }
}

/// One player's score sheet for Cascadia: a block for each animal, asking what tonight's
/// card counts, then the largest stretch of each habitat and the nature tokens.
struct CascadiaSheetView: View {
    let game: Cascadia.Game

    @EnvironmentObject private var store: CascadiaStore
    @Environment(\.dismiss) private var dismiss
    @State private var seat: Int
    @State private var sheet: Cascadia.Sheet
    /// The sheet as this seat was opened, to tell whether anything was tapped.
    @State private var opened: Cascadia.Sheet
    @State private var askLeave = false

    init(game: Cascadia.Game, seat: Int) {
        self.game = game
        let sheet = game.sheets[seat] ?? Cascadia.Sheet(cards: game.cards)
        _seat = State(initialValue: seat)
        _sheet = State(initialValue: sheet)
        _opened = State(initialValue: sheet)
    }

    private var name: String { game.players[seat] }

    /// The next seat round the table that has no sheet yet.
    private var next: Int? {
        let count = game.players.count, sheets = store.game?.sheets ?? game.sheets
        return (1..<max(count, 1)).map { (seat + $0) % count }.first { sheets[$0] == nil }
    }

    private static let most = 30

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Color.clear.frame(height: 0).id("top")
                        ForEach(Cascadia.Animal.allCases, id: \.self, content: block)
                        habitats
                        tokens
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }
                .onChange(of: seat) { proxy.scrollTo("top", anchor: .top) }
            }
            footer
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: sheet)
        .keepsWhatWasTapped(sheet != opened, by: name, asks: $askLeave) { dismiss() }
    }

    // MARK: Parts

    /// The name and what the sheet comes to so far, in sight all the way down.
    private var header: some View {
        let points = sheet.subtotal(cards: game.cards)
        return ZStack {
            VStack(spacing: 1) {
                Text(name)
                    .display(18)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text("\(points) points")
                    .type(13, .semibold)
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.2), value: points)
                    .accessibilityIdentifier("sheet.points")
            }
            .padding(.horizontal, 92)
            HStack {
                Button("Cancel") { if sheet != opened { askLeave = true } else { dismiss() } }
                    .buttonStyle(SmallButtonStyle(wide: false))
                Spacer()
                Button("Save") { keep(); dismiss() }
                    .buttonStyle(SmallButtonStyle(strong: true, wide: false))
                    .accessibilityIdentifier("sheet.close")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    /// One animal: its token, what its card counts, and the places to tap.
    private func block(_ animal: Cascadia.Animal) -> some View {
        let card = game.cards[animal], rule = Cascadia.rule(animal, card)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(animal.picture)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 46, height: 46)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: Cascadia.Card.own.contains(card) ? "\(animal.name) · \(card.rawValue.uppercased())" : animal.name)
                        .display(17)
                    Text(verbatim: Cascadia.explain(animal, card))
                        .type(12)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Text(verbatim: "\(sheet.points(animal, cards: game.cards))")
                    .display(22)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel("\(sheet.points(animal, cards: game.cards)) points")
                    .accessibilityIdentifier("\(animal.rawValue).points")
            }
            switch rule {
            case .groups(let first, let points, let open, _):
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(points.indices, id: \.self) { index in
                        size("\(first + index)" + (open && index == points.count - 1 ? "+" : ""), points: points[index], animal: animal, index: index)
                    }
                }
            case .table, .each:
                HStack {
                    Spacer()
                    CountStep(value: Binding(get: { sheet[animal][0] }, set: { sheet[animal][0] = $0 }), range: 0...Self.most,
                              id: animal.rawValue, name: animal.name)
                }
            }
        }
        .padding(12)
        .card()
    }

    /// A size to tap: a tap adds one of it, the small minus takes one back.
    private func size(_ title: String, points: Int, animal: Cascadia.Animal, index: Int) -> some View {
        let count = sheet[animal][index]
        return Button {
            if count < Self.most { sheet[animal][index] += 1 }
        } label: {
            VStack(spacing: 0) {
                Text(verbatim: title)
                    .display(20)
                Text("\(points) points")
                    .type(11)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(PrintPlate(face: count > 0 ? Theme.selected : Theme.well, side: Theme.edge, depth: 2.5, radius: 11, line: count > 0 ? 2.2 : 1.5,
                                   ink: count > 0 ? Theme.accent : Theme.cardLine, seed: 7 + index))
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Text(verbatim: "\(count)")
                        .display(14)
                        .monospacedDigit()
                        .foregroundStyle(Theme.onAccent)
                        .contentTransition(.numericText())
                        .frame(minWidth: 23, minHeight: 23)
                        .background(PrintPlate(face: Theme.accent, side: Theme.accentDeep, depth: 1.5, radius: 11, line: 1.4, seed: 5))
                        .offset(x: 4, y: -5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(verbatim: "\(animal.name), \(title): \(count)"))
        .accessibilityHint("Tap to add one.")
        .accessibilityIdentifier("\(animal.rawValue).\(index).plus")
        .overlay(alignment: .topLeading) {
            if count > 0 {
                Button {
                    sheet[animal][index] -= 1
                } label: {
                    PrintDisc(icon: .minus, size: 23, face: Theme.card, side: Theme.edge, tint: Theme.accent)
                        .offset(x: -4, y: -5)
                        .frame(width: 34, height: 40, alignment: .topLeading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: String(localized: "One fewer: \("\(animal.name), \(title)")")))
                .accessibilityIdentifier("\(animal.rawValue).\(index).minus")
            }
        }
        .animation(.snappy(duration: 0.15), value: count)
    }

    private var habitats: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Habitats").display(17)
            Text("The tiles of the largest connected stretch of each, a point for every tile.")
                .type(12)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Cascadia.Habitat.allCases, id: \.self) { habitat in
                counted(picture: { Image(habitat.picture).resizable().interpolation(.high) }, title: habitat.name, id: habitat.rawValue,
                        value: Binding(get: { sheet[habitat] }, set: { sheet[habitat] = $0 }))
            }
        }
        .padding(12)
        .card()
    }

    private var tokens: some View {
        counted(picture: { PrintIcon(.pine, size: 26).foregroundStyle(Theme.good) }, title: String(localized: "Nature tokens left"), id: "tokens", value: $sheet.tokens)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .card()
    }

    private func counted<Picture: View>(@ViewBuilder picture: () -> Picture, title: String, id: String, value: Binding<Int>) -> some View {
        HStack(spacing: 10) {
            picture()
                .scaledToFit()
                .frame(width: 36, height: 40)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .type(15, .semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            CountStep(value: value, range: 0...Self.most, id: id, name: title)
        }
        .frame(minHeight: 46)
    }

    /// On to the next player, or back to the table when every sheet is in.
    private var footer: some View {
        Group {
            if let next {
                Button("Next: \(game.players[next])") { keep(); move(to: next) }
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

    private func keep() { store.change { $0.set(sheet, for: seat) } }

    private func move(to other: Int) {
        seat = other
        sheet = store.game?.sheets[other] ?? Cascadia.Sheet(cards: game.cards)
        opened = sheet
    }
}
