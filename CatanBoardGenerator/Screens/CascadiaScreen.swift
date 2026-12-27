import SwiftUI
import SwiftData
import BoardCore

/// The score sheet for Cascadia: pick who played and by which cards, fill in each player's
/// sheet at the end of the game, and the result becomes a memory.
struct CascadiaScreen: View {
    @EnvironmentObject private var store: CascadiaStore

    var body: some View {
        if let game = store.game {
            if game.closed { result(game) } else { CascadiaSheets(game: game) }
        } else {
            CascadiaSetup()
        }
    }

    private func result(_ game: Cascadia.Game) -> some View {
        let scores = game.scoreboard
        return GameResultPage(kind: .cascadia, land: .cascadia, scores: scores, winners: game.winners,
                              summary: String(localized: "\(scores.places.first?.total ?? 0) points"), tableTitle: "Line by line",
                              back: ("Back to the sheets", .sheet, { store.change { $0.reopen() } }),
                              clear: { store.clear() }) {
            if game.tokensDecided || game.winners.count > 1 {
                Text(game.winners.count > 1 ? "Level on points and on nature tokens: they share the win." : "Level on points: whoever has more nature tokens left wins.")
                    .type(14)
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

extension Cascadia.Animal {
    var name: String {
        switch self {
        case .bear: return String(localized: "Bears")
        case .elk: return String(localized: "Elk")
        case .salmon: return String(localized: "Salmon")
        case .hawk: return String(localized: "Hawks")
        case .fox: return String(localized: "Foxes")
        }
    }

    var picture: String { "Cascadia" + rawValue.capitalized }
}

extension Cascadia.Habitat {
    var name: String {
        switch self {
        // "Mountains" alone already names the island's land, in the singular in Turkish.
        case .mountains: return String(localized: "cascadia.mountains", defaultValue: "Mountains")
        case .forests: return String(localized: "Forests")
        case .prairies: return String(localized: "Prairies")
        case .wetlands: return String(localized: "Wetlands")
        case .rivers: return String(localized: "Rivers")
        }
    }

    var picture: String { "Cascadia" + rawValue.capitalized }
}

extension Cascadia.Row {
    /// The line's name in the table of a memory.
    var title: String {
        switch self {
        case .bear, .elk, .salmon, .hawk, .fox: return Cascadia.Animal(rawValue: rawValue)?.name ?? rawValue
        case .habitats: return String(localized: "Habitats")
        case .largest: return String(localized: "Largest")
        case .tokens: return String(localized: "Tokens")
        }
    }
}

extension Cascadia.Cards {
    /// "A B C D A", or the name of the one card for all.
    var title: String {
        switch shared {
        case .family: return String(localized: "Family card")
        case .intermediate: return String(localized: "Intermediate card")
        default: return String(localized: "Cards \(letters ?? "")")
        }
    }
}

// MARK: Before the scoring

private struct CascadiaSetup: View {
    @EnvironmentObject private var store: CascadiaStore
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]

    @State private var picked: Set<String> = []
    @State private var prepared = false
    /// The cards of the animals, kept while a shared card is looked at.
    @State private var own = Cascadia.Cards()
    @State private var shared: Cascadia.Card?
    @AppStorage("cascadia.comparing") private var comparing = true

    /// Those picked, in the roster's order.
    private var table: [String] { players.map(\.name).filter(picked.contains) }
    private var ready: Bool { (2...Cascadia.maxPlayers).contains(table.count) }

    var body: some View {
        LandPage(land: .cascadia) {
            VStack(alignment: .leading, spacing: 18) {
                Pair(spacing: 14, alignment: .leading) {
                    Image("CascadiaEmblem")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 84, height: 84)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Score sheet")
                            .display(22)
                        Text("When the game is over, count what each land holds: animals, habitats and nature tokens. The sheet does the sums.")
                            .type(14)
                            .foregroundStyle(Theme.soft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Who played?").sectionLabel()
                    RosterPicker(names: players.map(\.name), selection: $picked, startsAdding: players.isEmpty)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Which scoring cards?").sectionLabel()
                    ChoicePills(options: [(value: nil, title: String(localized: "A to D")), (value: .family, title: String(localized: "Family")),
                                          (value: .intermediate, title: String(localized: "Intermediate"))],
                                selection: $shared)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    if shared == nil {
                        cards
                    } else {
                        Text("One card for all five animals: every group scores by its size.")
                            .type(13)
                            .foregroundStyle(Theme.muted)
                    }
                }

                Toggle(isOn: $comparing) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Points for the largest habitats")
                            .type(15, .semibold)
                        Text("Whoever has the largest of each habitat gets more. A first game may leave this out.")
                            .type(12)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(PrintToggleStyle())
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .card()

                VStack(spacing: 13) {
                    Button("Start scoring") {
                        store.start(Cascadia.Game(players: table, cards: shared.map { Cascadia.Cards($0) } ?? own, comparing: comparing))
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!ready)
                    if !ready {
                        Text("Pick two to four players.")
                            .type(13)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 14)
        }
        .onAppear {
            // The table of the game before: the same group mostly plays again.
            guard !prepared else { return }
            prepared = true
            let roster = Set(players.map(\.name))
            let last = party.visible(memories).first { $0.players != nil }.map { Set($0.table).intersection(roster) } ?? []
            let table = last.count >= 2 ? last : roster
            if table.count <= Cascadia.maxPlayers { picked = table }
        }
    }

    /// The card laid out for each animal.
    private var cards: some View {
        VStack(spacing: 7) {
            ForEach(Cascadia.Animal.allCases, id: \.self) { animal in
                HStack(spacing: 10) {
                    Image(animal.picture)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 40, height: 40)
                        .accessibilityHidden(true)
                    Text(verbatim: animal.name)
                        .type(15, .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ChoicePills(options: Cascadia.Card.own.map { (value: $0, title: $0.rawValue.uppercased()) },
                                selection: Binding(get: { own[animal] }, set: { own[animal] = $0 }), compact: true)
                        .frame(width: 184)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("card.\(animal.rawValue)")
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .card()
    }
}

// MARK: The sheets

/// A seat at the table, for the sheet that takes its counts.
private struct LandSeat: Identifiable {
    let id: Int
}

private struct CascadiaSheets: View {
    let game: Cascadia.Game

    @EnvironmentObject private var store: CascadiaStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var entering: LandSeat?
    @State private var askEnd = false

    var body: some View {
        let photos = players.photos, totals = game.totals
        LandPage(land: .cascadia) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Score sheets")
                        .display(26)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(verbatim: game.cards.title)
                        .type(12, .semibold)
                        .foregroundStyle(Theme.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.bottom, 4)

                ForEach(Array(game.players.enumerated()), id: \.offset) { seat, name in
                    Button {
                        entering = LandSeat(id: seat)
                    } label: {
                        row(name: name, photo: photos[name], total: game.sheets[seat] == nil ? nil : totals[seat])
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("seat.\(seat)")
                }
                if game.comparing {
                    Text(game.isComplete ? "The points for the largest habitats are in the totals." : "The points for the largest habitats are added once every sheet is in.")
                        .type(13)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        // It stands on the land, which is taller: the last line always clears it.
        .overlay(alignment: .bottom) {
            VStack(spacing: 14) {
                if !game.isComplete {
                    Text(game.missing == game.players.count ? String(localized: "Tap a player to fill in their sheet.") : String(localized: "\(game.missing) sheets to go"))
                        .type(14, .semibold)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .card(radius: 12)
                }
                // Opaque: it stands on the picture, also while there is nothing to show yet.
                Button("Show the result") {
                    withAnimation(.snappy(duration: 0.25)) { store.change { $0.close() } }
                }
                .buttonStyle(PrimaryButtonStyle(solid: true))
                .disabled(!game.isComplete)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        askEnd = true
                    } label: {
                        MenuLabel("End the game", icon: .cross)
                    }
                } label: {
                    PrintIcon(.dots, size: 22)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Game options")
            }
        }
        .sheet(item: $entering) { seat in
            CascadiaSheetView(game: game, seat: seat.id)
        }
        .alert("End the game?", isPresented: $askEnd) {
            Button("End the game", role: .destructive) { store.clear() }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The points so far are not saved.")
        }
    }

    /// One player: face, name, and their total once the sheet is in.
    private func row(name: String, photo: Data?, total: Int?) -> some View {
        HStack(spacing: 12) {
            Avatar(name: name, photo: photo, size: 44)
            Text(name)
                .type(16, .semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 2)
            if let total {
                Text(verbatim: "\(total)")
                    .display(24)
                    .monospacedDigit()
                PrintIcon(.pencil, size: 18)
                    .foregroundStyle(Theme.muted)
            } else {
                PrintDisc(icon: .plus, size: 38)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 70)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name + ", ") + (total.map { Text("\($0) points") } ?? Text("sheet not filled in")))
        .accessibilityAddTraits(.isButton)
    }
}
