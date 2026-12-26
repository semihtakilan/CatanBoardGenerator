import SwiftUI
import SwiftData
import BoardCore

/// The two games played with the same tiles.
enum OkeyVariant: String, CaseIterable {
    case okey, okey101

    var kind: GameKind { self == .okey ? .okey : .okey101 }
    var land: GameLand { GameLand(game: kind, picture: "WorldOkey", aspect: GameLand.okeyAspect) }
}

/// The counter for Okey and 101 Okey: pick the game and who plays, enter each hand as it
/// ends, and the finished game becomes a memory. Each of the two keeps its own game, so
/// changing over loses nothing.
struct OkeyScreen: View {
    @EnvironmentObject private var okey: OkeyStore
    @EnvironmentObject private var okey101: Okey101Store
    /// The one played last is the one it opens on.
    @AppStorage("okey.variant") private var variant = OkeyVariant.okey
    @State private var entry: HandEntry?

    var body: some View {
        Group {
            switch variant {
            case .okey:
                if let game = okey.game {
                    if game.isOver { result(game) } else { OkeyTable(game: game, variant: $variant, entry: $entry) }
                } else {
                    OkeySetup(variant: $variant)
                }
            case .okey101:
                if let game = okey101.game {
                    if game.isOver { result(game) } else { Okey101Table(game: game, variant: $variant, entry: $entry) }
                } else {
                    OkeySetup(variant: $variant)
                }
            }
        }
        // The sheet hangs here: a hand entered in it may end the game, and the table with it.
        .sheet(item: $entry) { entry in
            switch entry.variant {
            case .okey: if let game = okey.game { OkeyHandSheet(game: game, correcting: entry.correcting) }
            case .okey101: if let game = okey101.game { Okey101HandSheet(game: game, correcting: entry.correcting) }
            }
        }
    }

    private func result(_ game: Okey.Game) -> some View {
        let scores = game.scoreboard
        return GameResultPage(kind: .okey, land: variant.land, scores: scores, winners: game.winners,
                              summary: summary(scores, hands: game.hands.count), tableTitle: "Hand by hand",
                              back: back(stopped: game.stopped) { okey.change { $0.undo() } },
                              clear: { okey.clear() }) { EmptyView() }
    }

    private func result(_ game: Okey101.Game) -> some View {
        let scores = game.scoreboard
        return GameResultPage(kind: .okey101, land: variant.land, scores: scores, winners: game.winners,
                              summary: summary(scores, hands: game.hands.count), tableTitle: "Hand by hand",
                              back: back(stopped: game.stopped) { okey101.change { $0.undo() } },
                              clear: { okey101.clear() }) { EmptyView() }
    }

    private func summary(_ scores: Scoreboard, hands: Int) -> String {
        String(localized: "\(scores.places.first?.total ?? 0) points · \(hands) hands")
    }

    /// A game that was stopped goes on; one that ran to its end has its last hand put right.
    private func back(stopped: Bool, goOn: @escaping () -> Void) -> (title: LocalizedStringKey, icon: PrintIcon.Name, action: () -> Void) {
        stopped ? ("Keep playing", .undo, goOn)
                : ("Correct the last hand", .pencil, { entry = HandEntry(variant: variant, correcting: true) })
    }
}

/// The hand being entered: a new one, or the last one again.
struct HandEntry: Identifiable {
    let variant: OkeyVariant
    var correcting = false
    var id: String { "\(variant.rawValue).\(correcting)" }
}

/// "Okey | 101", at the top of the setup and of the table.
private struct VariantPills: View {
    @Binding var variant: OkeyVariant

    var body: some View {
        ChoicePills(options: OkeyVariant.allCases.map { (value: $0, title: $0.kind.name) }, selection: $variant)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: Before the game

private struct OkeySetup: View {
    @Binding var variant: OkeyVariant

    @EnvironmentObject private var okey: OkeyStore
    @EnvironmentObject private var okey101: Okey101Store
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]

    @State private var picked: Set<String> = []
    @State private var prepared = false
    /// Who plays with the first of those picked.
    @State private var partner: String?
    @AppStorage("okey.partners") private var partners = false
    @AppStorage("okey101.length") private var length = Okey101.usualLength
    @AppStorage("okey101.doubling") private var doubling = true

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
                        Text("Score counter")
                            .display(22)
                        Text(variant == .okey
                             ? "Everyone starts with \(Okey.start) points. Whoever finishes a hand takes points off the others. When somebody runs out, the highest total wins."
                             : "Say who finished and what the others had left; the counter does the sums. The lowest total wins.")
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

                if variant == .okey101 { rules }

                VStack(spacing: 13) {
                    Button("Start counting", action: start)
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

    private var rules: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("Hands to play")
                    .type(15, .semibold)
                Spacer(minLength: 4)
                CountStep(value: $length, range: Okey101.lengths, id: "length", name: String(localized: "Hands to play"))
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .frame(minHeight: 60)
            Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14)
            Toggle(isOn: $doubling) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Doubling")
                        .type(15, .semibold)
                    Text("Finishing with the okey, with pairs or straight from the hand doubles the hand.")
                        .type(12)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(PrintToggleStyle())
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .card()
    }

    private func start() {
        switch variant {
        case .okey: okey.start(Okey.Game(players: seated, partners: paired))
        case .okey101: okey101.start(Okey101.Game(players: seated, partners: paired, length: length, doubling: doubling))
        }
    }
}

/// A number with a minus and a plus beside it.
struct CountStep: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let id: String
    let name: String

    var body: some View {
        HStack(spacing: 0) {
            step(.minus, by: -1)
            Text(verbatim: "\(value)")
                .display(20)
                .monospacedDigit()
                .frame(minWidth: 30)
                .accessibilityLabel(Text(verbatim: "\(name): \(value)"))
                .accessibilityIdentifier("\(id).value")
            step(.plus, by: 1)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func step(_ icon: PrintIcon.Name, by change: Int) -> some View {
        let enabled = range.contains(value + change)
        return Button {
            value += change
        } label: {
            PrintDisc(icon: icon, size: 34, face: Theme.card, side: Theme.edge, tint: enabled ? Theme.accent : Theme.edge)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(verbatim: change > 0 ? String(localized: "One more: \(name)") : String(localized: "One fewer: \(name)")))
        .accessibilityIdentifier("\(id).\(change > 0 ? "plus" : "minus")")
    }
}

// MARK: During the game

/// What both tables share: the change-over, the hand's number, the players, the hands so far
/// and the way to end the hand.
private struct HandsTable<Rows: View>: View {
    @Binding var variant: OkeyVariant
    @Binding var entry: HandEntry?
    let title: String
    /// Beside the title: how the game is played.
    let note: String
    let hint: String
    let scores: Scoreboard
    let undo: () -> Void
    let stop: () -> Void
    let clear: () -> Void
    @ViewBuilder let rows: Rows

    @State private var askEnd = false
    @State private var askUndo = false

    var body: some View {
        LandPage(land: variant.land) {
            VStack(alignment: .leading, spacing: 10) {
                VariantPills(variant: $variant)
                    .padding(.bottom, 6)
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: title)
                        .display(26)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(verbatim: note)
                        .type(12, .semibold)
                        .foregroundStyle(Theme.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

                // Said while the first hand is played; by the second they know.
                if scores.rounds.isEmpty {
                    Text(verbatim: hint)
                        .type(14)
                        .foregroundStyle(Theme.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                rows
                    .padding(.top, 2)

                if !scores.rounds.isEmpty {
                    Text("Hands so far").sectionLabel().padding(.top, 10)
                    ScoreTable(scores: scores)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        // It stands on the land, which is taller: the last line always clears it.
        .overlay(alignment: .bottom) {
            Button("End hand") { entry = HandEntry(variant: variant) }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if !scores.rounds.isEmpty {
                        Button {
                            entry = HandEntry(variant: variant, correcting: true)
                        } label: {
                            MenuLabel("Correct the last hand", icon: .pencil)
                        }
                        Button {
                            askUndo = true
                        } label: {
                            MenuLabel("Take back the last hand", icon: .undo)
                        }
                        Button(action: stop) {
                            MenuLabel("Finish here and see who won", icon: .crown)
                        }
                    }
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
        .staysAwake()
        .alert("Take back the last hand?", isPresented: $askUndo) {
            Button("Take back", role: .destructive, action: undo)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its points will be gone.")
        }
        .alert("End the game?", isPresented: $askEnd) {
            Button("End the game", role: .destructive, action: clear)
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The points so far are not saved.")
        }
    }
}

/// One player at the table: place, face, name with a line under it, and total.
private struct HandsRow<Under: View, Beside: View>: View {
    let name: String
    let photo: Data?
    let total: Int
    let leads: Bool
    @ViewBuilder let under: Under
    @ViewBuilder let beside: Beside

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: name, photo: photo, size: 44, highlighted: leads)
                .overlay(Circle().strokeBorder(leads ? Theme.crown : .clear, lineWidth: 2))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(name)
                    .type(16, .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                under
            }
            Spacer(minLength: 2)
            beside
            Text(verbatim: "\(total)")
                .display(24)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minWidth: 46, alignment: .trailing)
                .accessibilityLabel(Text(verbatim: name + ": ") + Text("\(total) points"))
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 70)
        .card()
    }
}

/// "with Deniz", under the name of someone who plays in a pair.
private struct PartnerLine: View {
    let name: String

    var body: some View {
        Text("with \(name)")
            .type(12, .medium)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

private struct OkeyTable: View {
    let game: Okey.Game
    @Binding var variant: OkeyVariant
    @Binding var entry: HandEntry?

    @EnvironmentObject private var store: OkeyStore
    @Query(sort: \Player.createdAt) private var players: [Player]

    var body: some View {
        let photos = players.photos, totals = game.totals, best = totals.max()
        HandsTable(variant: $variant, entry: $entry,
                   title: String(localized: "Hand \(game.handNumber)"),
                   note: game.partners ? String(localized: "In pairs") : String(localized: "Each alone"),
                   hint: String(localized: "When a hand ends, say who finished it."),
                   scores: game.scoreboard,
                   undo: { store.change { $0.undo() } }, stop: { withAnimation(.snappy(duration: 0.25)) { store.change { $0.stop() } } },
                   clear: { store.clear() }) {
            ForEach(Array(game.players.enumerated()), id: \.offset) { seat, name in
                let leads = !game.hands.isEmpty && totals[seat] == best
                HandsRow(name: name, photo: photos[name], total: totals[seat], leads: leads) {
                    if game.partners { PartnerLine(name: game.players[Partners.across(seat)]) }
                    // What is left of the points they began with.
                    PrintMeter(share: CGFloat(totals[seat]) / CGFloat(Okey.start), color: leads ? Theme.crown : Theme.forest)
                        .accessibilityHidden(true)
                } beside: { EmptyView() }
            }
        }
    }
}

private struct Okey101Table: View {
    let game: Okey101.Game
    @Binding var variant: OkeyVariant
    @Binding var entry: HandEntry?

    @EnvironmentObject private var store: Okey101Store
    @Query(sort: \Player.createdAt) private var players: [Player]

    var body: some View {
        let photos = players.photos, totals = game.totals, best = totals.min()
        HandsTable(variant: $variant, entry: $entry,
                   title: String(localized: "Hand \(game.handNumber) of \(game.length)"),
                   note: game.partners ? String(localized: "In pairs") : String(localized: "Each alone"),
                   hint: String(localized: "A playable tile or an okey thrown away, a wrong opening: tap +101 beside the player."),
                   scores: game.scoreboard,
                   undo: { store.change { $0.undo() } }, stop: { withAnimation(.snappy(duration: 0.25)) { store.change { $0.stop() } } },
                   clear: { store.clear() }) {
            ForEach(Array(game.players.enumerated()), id: \.offset) { seat, name in
                HandsRow(name: name, photo: photos[name], total: totals[seat], leads: !game.hands.isEmpty && totals[seat] == best) {
                    if game.partners { PartnerLine(name: game.players[Partners.across(seat)]) }
                } beside: { mistakes(seat, name: name) }
            }
        }
        .sensoryFeedback(.selection, trigger: game.mistakes)
    }

    /// The mistakes of this hand: a tap writes 101, the small minus takes one back.
    private func mistakes(_ seat: Int, name: String) -> some View {
        let count = game.mistakes[seat]
        return HStack(spacing: 0) {
            if count > 0 {
                Button {
                    store.change { $0.addMistake(-1, for: seat) }
                } label: {
                    PrintDisc(icon: .minus, size: 28, face: Theme.card, side: Theme.edge, tint: Theme.accent)
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Take back a penalty: \(name)")
                .accessibilityIdentifier("mistake.\(seat).minus")
            }
            Button {
                store.change { $0.addMistake(1, for: seat) }
            } label: {
                Text(verbatim: "+\(max(1, count) * Okey101.base)")
                    .type(14, .bold)
                    .monospacedDigit()
                    .fixedSize()
                    .foregroundStyle(count > 0 ? Theme.onAccent : Theme.soft)
                    .padding(.horizontal, 9)
                    .frame(minHeight: 32)
                    .background(PrintPlate(face: count > 0 ? Theme.accent : Theme.well, side: count > 0 ? Theme.accentDeep : Theme.edge, depth: 2.5,
                                           radius: 9, line: 1.6, ink: Theme.cardLine, seed: 65))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Add a penalty of 101: \(name)")
            .accessibilityValue(Text(verbatim: "\(count * Okey101.base)"))
            .accessibilityIdentifier("mistake.\(seat).plus")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
