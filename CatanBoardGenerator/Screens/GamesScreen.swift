import SwiftUI
import BoardCore

/// "Games": every game's own tool, one card each. Picking a card opens the tool: the
/// island's map and setup, or the card game's score counter.
struct GamesScreen: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var counter: CounterStore
    @EnvironmentObject private var harmonies: HarmoniesStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("What are you playing tonight?")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)

                NavigationLink(value: GameTool.island) {
                    GameCard(title: GameKind.catan.name,
                             about: String(localized: "A map generator: a fair island, laid out piece by piece."),
                             status: app.island?.label ?? "") {
                        if let config = app.island {
                            BoardPicture(island: IslandStore.shared.island(for: config), look: app.look)
                                .padding(.vertical, 8)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("game.island")

                NavigationLink(value: GameTool.flip7) {
                    GameCard(title: GameKind.flip7.name,
                             about: String(localized: "A score counter: tap the cards each player turned up and the round adds itself up."),
                             status: counterStatus) {
                        CardFan()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("game.flip7")

                NavigationLink(value: GameTool.harmonies) {
                    GameCard(title: GameKind.harmonies.name,
                             about: String(localized: "A score sheet: count what each board holds at the end and the sums are done."),
                             status: harmonies.game == nil ? String(localized: "End-of-game scoring") : String(localized: "Scoring in progress")) {
                        TokenLandscape()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("game.harmonies")

                Text("Board Night is an unofficial companion, not made or endorsed by the games' makers. Game names belong to their owners.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("tab.games")
    }

    /// A game left in the middle says so on its card.
    private var counterStatus: String {
        if let game = counter.game, !game.isOver { return String(localized: "Round \(game.roundNumber) in progress") }
        return String(localized: "Up to \(Flip7.target) points")
    }
}

/// One game's card: its picture, its name, what the tool does and where it stands.
private struct GameCard<Picture: View>: View {
    let title: String
    let about: String
    let status: String
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture()
                .frame(height: 144)
                .frame(maxWidth: .infinity)
                .background(Theme.well)
                .clipped()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: title)
                    .font(.display(21))
                Text(verbatim: about)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text(verbatim: status)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer()
                    HStack(spacing: 2) {
                        Text("Open")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.accent)
                }
                .padding(.top, 2)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .foregroundStyle(Theme.text)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .shadow(color: Theme.shadow.opacity(0.1), radius: 10, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [title, about, status].filter { !$0.isEmpty }.joined(separator: ". ")))
        .accessibilityAddTraits(.isButton)
    }
}

/// A few stacks of round tokens, as a board of the game holds them: the score sheet's picture.
private struct TokenLandscape: View {
    private let stacks: [[Color]] = [
        [Theme.chocolate, Theme.grass],
        [Theme.stone, Theme.stone, Theme.stone],
        [Theme.wheat],
        [Theme.classicSea],
        [Theme.chocolate, Theme.chocolate, Theme.grass],
        [Theme.stone, Theme.brick],
    ]

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(stacks.enumerated()), id: \.offset) { _, colors in
                TokenStack(colors: colors, size: 42)
                    .frame(width: 42, height: 84)
                    .shadow(color: Theme.shadow.opacity(0.14), radius: 3, y: 2)
            }
        }
        .padding(.bottom, 26)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// A hand of cards, fanned out: the counter's picture, in the look of its own cards.
private struct CardFan: View {
    private let cards: [(title: String, on: Bool)] = [("3", false), ("7", true), ("12", true), ("+4", false), ("×2", true)]

    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                let lean = Double(index - 2)
                CardFace(title: card.title, on: card.on)
                    .frame(width: 58)
                    .rotationEffect(.degrees(lean * 7))
                    .offset(y: abs(lean) * abs(lean) * 5)
                    .shadow(color: Theme.shadow.opacity(0.12), radius: 4, y: 2)
            }
        }
        .padding(.bottom, 8)
    }
}
