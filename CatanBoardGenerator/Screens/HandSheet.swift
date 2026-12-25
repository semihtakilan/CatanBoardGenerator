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

    init(seat: Int, hand: Flip7.Hand?) {
        _seat = State(initialValue: seat)
        _hand = State(initialValue: hand ?? Flip7.Hand())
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
                VStack(alignment: .leading, spacing: 18) {
                    points
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Number cards").sectionLabel()
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                            ForEach(Flip7.numbers, id: \.self) { number in
                                let on = hand.numbers.contains(number)
                                CardButton(title: "\(number)", on: on, dimmed: hand.bust || (!on && hand.isFull)) {
                                    hand.toggle(number: number)
                                }
                                .disabled(!on && hand.isFull)
                                .accessibilityIdentifier("card.\(number)")
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Extra cards").sectionLabel()
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                            ForEach(Flip7.adders, id: \.self) { adder in
                                CardButton(title: "+\(adder)", on: hand.adders.contains(adder), dimmed: hand.bust, small: true) {
                                    hand.toggle(adder: adder)
                                }
                                .accessibilityIdentifier("extra.\(adder)")
                            }
                            CardButton(title: "×2", on: hand.doubled, dimmed: hand.bust, small: true) {
                                hand.toggleDoubled()
                            }
                            .accessibilityLabel("Double")
                            .accessibilityIdentifier("extra.double")
                        }
                    }
                    bust
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            footer
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(name)
                    .font(.display(18))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("Round \(counter.game?.roundNumber ?? 1)")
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
                    .accessibilityIdentifier("hand.close")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 2)
    }

    /// The hand's points, and how they came about.
    private var points: some View {
        VStack(spacing: 4) {
            Text(verbatim: "\(hand.points)")
                .font(.display(60))
                .monospacedDigit()
                .foregroundStyle(hand.bust ? Theme.warn : Theme.text)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: hand.points)
                .accessibilityLabel("\(hand.points) points")
                .accessibilityIdentifier("hand.points")
            Text(sum)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(hand.bust ? Theme.warn : Theme.muted)
                .multilineTextAlignment(.center)
                .frame(minHeight: 20)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .card(radius: 20)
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

    /// A number came a second time: the round is lost.
    private var bust: some View {
        Button {
            hand = hand.bust ? Flip7.Hand() : .busted
        } label: {
            HStack(spacing: 10) {
                Image(systemName: hand.bust ? "xmark.circle.fill" : "xmark.circle")
                    .font(.system(size: 19))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Bust")
                        .font(.system(size: 16, weight: .bold))
                    Text("A number came twice: no points.")
                        .font(.system(size: 12))
                        .opacity(0.85)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(hand.bust ? Theme.onAccent : Theme.warn)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(hand.bust ? Theme.warn : Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.warn.opacity(hand.bust ? 0 : 0.55), lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bust")
        .accessibilityAddTraits(hand.bust ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("hand.bust")
    }

    /// On to the next player, or back to the table when every hand is in.
    private var footer: some View {
        Group {
            if let next, players.indices.contains(next) {
                Button("Next: \(players[next])") { keep(); move(to: next) }
                    .accessibilityIdentifier("hand.next")
            } else {
                Button("Done") { keep(); dismiss() }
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
    }
}

/// A card's face: paper when it lies in the deck, the set's brick red when it is in the hand.
struct CardFace: View {
    let title: String
    let on: Bool
    var small = false

    var body: some View {
        Text(verbatim: title)
            .font(.display(small ? 17 : 24))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(on ? Theme.onAccent : Theme.strong)
            .frame(maxWidth: .infinity)
            .frame(height: small ? 52 : 64)
            .background(on ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(on ? Theme.accentDeep : Theme.edge, lineWidth: 1.5))
            .background(on ? Theme.accentDeep : Theme.edge, in: RoundedRectangle(cornerRadius: 13, style: .continuous).offset(y: 3))
            .padding(.bottom, 3)
    }
}

/// A card to tap.
private struct CardButton: View {
    let title: String
    let on: Bool
    var dimmed = false
    var small = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CardFace(title: title, on: on, small: small)
                .opacity(dimmed && !on ? 0.4 : (dimmed ? 0.6 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
