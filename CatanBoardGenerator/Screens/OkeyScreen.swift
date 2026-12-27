import SwiftUI
import SwiftData
import BoardCore

extension Yazboz.Kind {
    var game: GameKind { self == .okey ? .okey : .okey101 }
    var land: GameLand { GameLand(game: game, picture: "WorldOkey", aspect: GameLand.okeyAspect) }
}

extension Yazboz {
    /// The name of the line under the hands, in the table of a memory.
    static func title(piece: String) -> String? {
        switch piece {
        case Kind.okey.pieces: return String(localized: "Indicator")
        case Kind.okey101.pieces: return String(localized: "Penalties")
        default: return nil
        }
    }
}

/// The score pad for Okey and 101 Okey: pick the game and who plays, write on the pad, and
/// the finished game becomes a memory. Each of the two keeps its own pad, so changing over
/// loses nothing.
struct OkeyScreen: View {
    @EnvironmentObject private var store: YazbozStore
    /// The one played last is the one it opens on.
    @AppStorage("okey.variant") private var variant = Yazboz.Kind.okey

    var body: some View {
        if let game = store.game?[variant] {
            if game.isOver { result(game) } else { YazbozPad(game: game, variant: $variant).id(variant) }
        } else {
            OkeySetup(variant: $variant)
        }
    }

    private func result(_ game: Yazboz.Game) -> some View {
        let scores = game.scoreboard
        return GameResultPage(kind: variant.game, land: variant.land, scores: scores, winners: game.winners,
                              summary: String(localized: "\(scores.places.first?.total ?? 0) points · \(game.hands) hands"), tableTitle: "Hand by hand",
                              back: ("Back to the pad", .undo, { store.edit(variant) { $0.undo() } }),
                              clear: { store.tearOff(variant) }) { EmptyView() }
    }
}

/// "Okey | 101", at the top of the setup.
private struct VariantPills: View {
    @Binding var variant: Yazboz.Kind

    var body: some View {
        ChoicePills(options: Yazboz.Kind.allCases.map { (value: $0, title: $0.game.name) }, selection: $variant)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: Before the game

private struct OkeySetup: View {
    @Binding var variant: Yazboz.Kind

    @EnvironmentObject private var store: YazbozStore
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]

    @State private var picked: Set<String> = []
    @State private var prepared = false
    /// Who plays with the first of those picked.
    @State private var partner: String?
    @AppStorage("okey.partners") private var partners = false

    /// Those picked, in the roster's order.
    private var names: [String] { players.map(\.name).filter(picked.contains) }
    private var sizes: ClosedRange<Int> { variant == .okey ? 4...4 : 2...4 }
    private var ready: Bool { sizes.contains(names.count) }
    private var paired: Bool { partners && names.count == Partners.seats }

    /// The partner of the first player: the one chosen, while they are still at the table.
    private var across: String? {
        guard paired else { return nil }
        return partner.flatMap { names.dropFirst().contains($0) ? $0 : nil } ?? names[2]
    }

    /// As they sit: partners across from each other.
    private var seated: [String] {
        guard let across else { return names }
        let others = names.dropFirst().filter { $0 != across }
        return [names[0], others[0], across, others[1]]
    }

    var body: some View {
        LandPage(land: variant.land) {
            VStack(alignment: .leading, spacing: 18) {
                VariantPills(variant: $variant)

                Pair(spacing: 14, alignment: .leading) {
                    Image("OkeyEmblem")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 84, height: 84)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Score pad")
                            .display(22)
                        Text(variant == .okey
                             ? "Tap whoever finished and the hand is written: the others lose their points, starting from \(Yazboz.Kind.okey.start)."
                             : "Like the pad on paper: type the numbers, the totals are always added up. The lowest total wins.")
                            .type(14)
                            .foregroundStyle(Theme.soft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Who is playing?").sectionLabel()
                    RosterPicker(names: players.map(\.name), selection: $picked, startsAdding: players.isEmpty)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("How do you play?").sectionLabel()
                    ChoicePills(options: [(value: false, title: String(localized: "Each alone")), (value: true, title: String(localized: "In pairs"))],
                                selection: $partners)
                    if partners { pairs }
                }

                VStack(spacing: 13) {
                    Button("Open the pad", action: start)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!ready)
                    if !ready {
                        Text(variant == .okey ? "Pick four players." : "Pick two to four players.")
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
            if table.count <= Partners.seats { picked = table }
        }
    }

    /// Who plays with whom: the first player's partner is picked, the other two are a pair.
    @ViewBuilder private var pairs: some View {
        if let across {
            VStack(alignment: .leading, spacing: 9) {
                Text("Who plays with \(names[0])?")
                    .type(15, .semibold)
                ChoicePills(options: names.dropFirst().map { (value: $0, title: $0) },
                            selection: Binding(get: { across }, set: { partner = $0 }), compact: true)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("partner")
                Text(verbatim: "\(seated[0]) + \(seated[2])  ·  \(seated[1]) + \(seated[3])")
                    .type(13)
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("pairs")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        } else {
            Text("Pairs need four players; with fewer, each plays alone.")
                .type(13)
                .foregroundStyle(Theme.muted)
        }
    }

    private func start() {
        store.put(Yazboz.Game(kind: variant, players: seated, partners: paired))
    }
}
