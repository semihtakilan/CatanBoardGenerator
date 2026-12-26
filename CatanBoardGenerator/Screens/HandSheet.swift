import SwiftUI
import BoardCore

/// One player's cards for the round: tap what they turned up, the points add up above.
/// It moves on to the next player without a hand, so a round is entered in one go.
struct HandSheet: View {
    @EnvironmentObject private var counter: CounterStore
    @Environment(\.dismiss) private var dismiss

    /// Whose cards these are: a seat at the table.
    @State private var seat: Int
    @State private var hand: Flip7.Hand
    /// The hand as this seat was opened, to tell whether anything was tapped.
    @State private var opened: Flip7.Hand
    @State private var askLeave = false
    /// The cards that were picked when "Bust" was tapped, in case it was tapped by mistake.
    @State private var beforeBust: Flip7.Hand?

    init(seat: Int, hand: Flip7.Hand?) {
        _seat = State(initialValue: seat)
        _hand = State(initialValue: hand ?? Flip7.Hand())
        _opened = State(initialValue: hand ?? Flip7.Hand())
    }

    private var players: [String] { counter.game?.players ?? [] }
    private var name: String { players.indices.contains(seat) ? players[seat] : "" }

    /// The next seat round the table that has no hand yet.
    private var next: Int? {
        guard let game = counter.game else { return nil }
        let count = game.players.count
        return (1..<max(count, 1)).map { (seat + $0) % count }.first { game.current[$0] == nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        points
                        bust
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Number cards").sectionLabel()
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11), count: 5), spacing: 10) {
                            ForEach(Flip7.numbers, id: \.self) { number in
                                let on = hand.numbers.contains(number)
                                CardButton(title: "\(number)", picture: "Flip7Card\(number)", on: on, dimmed: hand.bust || (!on && hand.isFull)) {
                                    if takeBackBust(), hand.numbers.contains(number) { return }
                                    hand.toggle(number: number)
                                }
                                .disabled(!on && hand.isFull)
                                .accessibilityIdentifier("card.\(number)")
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Extra cards").sectionLabel()
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11), count: 6), spacing: 10) {
                            ForEach(Flip7.adders, id: \.self) { adder in
                                CardButton(title: "+\(adder)", picture: "Flip7CardPlus\(adder)", on: hand.adders.contains(adder), dimmed: hand.bust) {
                                    if takeBackBust(), hand.adders.contains(adder) { return }
                                    hand.toggle(adder: adder)
                                }
                                .accessibilityIdentifier("extra.\(adder)")
                            }
                            CardButton(title: String(localized: "Double"), picture: "Flip7CardDouble", on: hand.doubled, dimmed: hand.bust) {
                                if takeBackBust(), hand.doubled { return }
                                hand.toggleDoubled()
                            }
                            .accessibilityIdentifier("extra.double")
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            footer
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        // The cards carry their own large numbers; the words leave them their room.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.selection, trigger: hand)
        .keepsWhatWasTapped(hand != opened, by: name, asks: $askLeave) { dismiss() }
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(name)
                    .display(18)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("Round \(counter.game?.roundNumber ?? 1)")
                    .type(12, .medium)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 92)
            HStack {
                Button("Cancel") {
                    if hand != opened { askLeave = true } else { dismiss() }
                }
                    .buttonStyle(SmallButtonStyle(wide: false))
                Spacer()
                Button("Save") { keep(); dismiss() }
                    .buttonStyle(SmallButtonStyle(strong: true, wide: false))
                    .accessibilityIdentifier("hand.close")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 2)
    }

    /// The hand's points, and how they came about. Its height is fixed: the cards below
    /// must not move under the finger.
    private var points: some View {
        HStack(spacing: 10) {
            Text(verbatim: "\(hand.points)")
                .display(40)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(hand.bust ? Theme.warn : Theme.text)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: hand.points)
                .frame(width: 68)
                .accessibilityLabel("\(hand.points) points")
                .accessibilityIdentifier("hand.points")
            HandCut(radius: 1, seed: 9).fill(Theme.edge).frame(width: 2.4, height: 38).accessibilityHidden(true)
            Text(sum)
                .type(13.5, .medium)
                .foregroundStyle(hand.bust ? Theme.warn : Theme.soft)
                .lineLimit(3)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: 70)
        .card()
    }

    /// "(12 + 7) × 2 + 6", and the bonus of a full hand.
    private var sum: String {
        if hand.bust { return String(localized: "Bust: no points this round") }
        if hand.numbers.isEmpty && hand.adders.isEmpty { return String(localized: "Tap the cards they turned up.") }
        var parts: [String] = []
        if !hand.numbers.isEmpty {
            let numbers = hand.numbers.map(String.init).joined(separator: " + ")
            parts.append(hand.doubled ? (hand.numbers.count > 1 ? "(\(numbers)) × 2" : "\(numbers) × 2") : numbers)
        }
        parts.append(contentsOf: hand.adders.map(String.init))
        var line = parts.joined(separator: " + ")
        if hand.isFull { line += "\n" + String(localized: "Seven different numbers: \(Flip7.sevenBonus) more points") }
        return line
    }

    private static let lost = Color(light: 0xB4432C, dark: 0x9C3A26)

    /// A number came a second time: the round is lost. Beside the points, so that it is in
    /// reach on the smallest screen too.
    private var bust: some View {
        Button {
            if !takeBackBust() {
                beforeBust = hand
                hand = .busted
            }
        } label: {
            VStack(spacing: 2) {
                Image("Flip7CardBust")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: 34)
                    .overlay(alignment: .bottomTrailing) {
                        if hand.bust { PrintDisc(icon: .check, size: 20, face: Theme.card, tint: Theme.warn, flat: true).offset(x: 13, y: 3) }
                    }
                Text("Bust")
                    .type(15, .bold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(hand.bust ? Theme.onAccent : Theme.warn)
            .padding(.horizontal, 6)
            .frame(width: 86, height: 70)
            .background(PrintPlate(face: hand.bust ? HandSheet.lost : Theme.card, side: hand.bust ? nil : Theme.edge, depth: hand.bust ? 0 : 3,
                                   ink: hand.bust ? Theme.blockLine : Theme.warn, seed: 71))
            .offset(y: hand.bust ? 3 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bust")
        .accessibilityHint("A number came twice: no points.")
        .accessibilityAddTraits(hand.bust ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("hand.bust")
    }

    /// A bust taken back brings the cards back that were picked before it.
    @discardableResult private func takeBackBust() -> Bool {
        guard hand.bust else { return false }
        hand = beforeBust ?? Flip7.Hand()
        beforeBust = nil
        return true
    }

    /// On to the next player, or back to the table when every hand is in.
    private var footer: some View {
        Group {
            if let next, players.indices.contains(next) {
                Button("Next: \(players[next])") { keep(); move(to: next) }
                    .accessibilityIdentifier("hand.next")
            } else {
                Button("Save") { keep(); dismiss() }
                    .accessibilityIdentifier("hand.done")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Theme.bg)
    }

    private func keep() {
        counter.set(hand, for: seat)
    }

    private func move(to other: Int) {
        seat = other
        hand = counter.game?.current[other] ?? Flip7.Hand()
        opened = hand
        beforeBust = nil
    }
}

/// A card to tap, as it is printed. In the hand it is lifted out of the row, with a red
/// edge and a tick.
private struct CardButton: View {
    /// What the card is called: its number is in the picture.
    let title: String
    let picture: String
    let on: Bool
    var dimmed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(picture)
                .resizable()
                .interpolation(.high)
                .aspectRatio(332.0 / 432.0, contentMode: .fit)
                .dusk(on ? 1 : 0.86)
                .background { if on { HandCut(radius: 12, seed: 75, wobble: 0.8).fill(Theme.accent).padding(-4) } }
                .overlay(alignment: .topTrailing) {
                    if on { PrintDisc(icon: .check, size: 22, flat: true).offset(x: 8, y: -8) }
                }
                .offset(y: on ? -2 : 0)
                .opacity(dimmed && !on ? 0.38 : (dimmed ? 0.6 : 1))
                .animation(.snappy(duration: 0.15), value: on)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
