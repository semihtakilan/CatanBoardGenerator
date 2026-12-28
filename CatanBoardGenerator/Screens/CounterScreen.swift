import SwiftUI
import SwiftData
import BoardCore

/// The counter: keeps the score of a card game. Pick who plays, enter each round's cards,
/// and the finished game becomes a memory. It is opened from the games tab.
struct CounterScreen: View {
    @EnvironmentObject private var counter: CounterStore

    var body: some View {
        Group {
            if let game = counter.game {
                if game.isOver {
                    CounterResult(game: game)
                } else {
                    CounterRound(game: game)
                }
            } else {
                CounterSetup()
            }
        }
    }
}

// MARK: Before the game

private struct CounterSetup: View {
    @EnvironmentObject private var counter: CounterStore
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]

    @State private var picked: Set<String> = []
    @State private var prepared = false
    @State private var showGuide = false

    /// Those picked, in the roster's order: the order they are listed in all game.
    private var table: [String] { players.map(\.name).filter(picked.contains) }

    var body: some View {
        LandPage(land: .flip7) {
            VStack(alignment: .leading, spacing: 18) {
                Pair(spacing: 14, alignment: .leading) {
                    Image("Flip7Emblem")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 84, height: 84)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Score counter")
                            .display(22)
                        Text("Tap the cards each player turned up. The counter adds them up, round after round, until someone reaches \(Flip7.target).")
                            .type(14)
                            .foregroundStyle(Theme.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        // The rules, for a table that is new to the game or out of practice.
                        Button { showGuide = true } label: { PrintLabel("How to play", icon: .sheet, size: 16) }
                            .buttonStyle(SmallButtonStyle(wide: false))
                            .padding(.top, 5)
                            .accessibilityIdentifier("guide.open")
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Who is playing?").sectionLabel()
                    RosterPicker(names: players.map(\.name), selection: $picked, startsAdding: players.isEmpty)
                }

                VStack(spacing: 13) {
                    Button("Start counting") { counter.start(players: table) }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(table.count < 2)
                    if table.count < 2 {
                        Text("Pick at least two players.")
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
            picked = last.count >= 2 ? last : roster
        }
        .sheet(isPresented: $showGuide) { GuideSheet(kind: .flip7) }
    }
}

// MARK: During the game

/// A seat at the table, for the sheet that takes its cards.
private struct Seat: Identifiable {
    let id: Int
}

private struct CounterRound: View {
    let game: Flip7.Game

    @EnvironmentObject private var counter: CounterStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var entering: Seat?
    @State private var askEnd = false
    @State private var askEmpty = false
    @State private var showGuide = false

    var body: some View {
        let photos = players.photos
        let totals = game.totals
        let places = Dictionary(game.scoreboard.places.map { ($0.name, $0.rank) }, uniquingKeysWith: { first, _ in first })
        let played = totals.contains { $0 != 0 }
        LandPage(land: .flip7) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Round \(game.roundNumber)")
                        .display(26)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(verbatim: "Flip 7 · \(Flip7.target)")
                        .type(12, .semibold)
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.bottom, 4)

                ForEach(Array(game.players.enumerated()), id: \.offset) { seat, name in
                    Button {
                        entering = Seat(id: seat)
                    } label: {
                        // Before the first points nobody is ahead of anybody.
                        SeatRow(name: name, photo: photos[name], total: totals[seat], hand: game.current[seat],
                                rank: played ? places[name] : nil, leads: played && places[name] == 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("seat.\(seat)")
                }

                if !game.rounds.isEmpty {
                    Text("Rounds so far").sectionLabel().padding(.top, 10)
                    ScoreTable(scores: game.scoreboard)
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
                // Nobody has to enter a hand that scored nothing.
                // How to enter one is said in the first round; by the second they know.
                if !game.roundIsComplete && !(game.roundIsEmpty && !game.rounds.isEmpty) {
                    Text(game.roundIsEmpty ? String(localized: "Tap a player to enter their cards.") : String(localized: "Players without cards get 0 points."))
                        .type(14, .semibold)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .card(radius: 12)
                }
                Button("End round") {
                    // With no hand at all the round may be one where everybody bust, or a
                    // slip of the thumb: that one is asked about first.
                    if game.roundIsEmpty {
                        askEmpty = true
                    } else {
                        withAnimation(.snappy(duration: 0.25)) { counter.closeRound() }
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    // A rule in doubt is looked up without leaving the round.
                    Button {
                        showGuide = true
                    } label: {
                        MenuLabel("How to play", icon: .sheet)
                    }
                    if !game.rounds.isEmpty {
                        Button {
                            counter.reopenRound()
                        } label: {
                            MenuLabel("Take back the last round", icon: .undo)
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
        .sheet(item: $entering) { seat in
            HandSheet(seat: seat.id, hand: game.current[seat.id])
        }
        .sheet(isPresented: $showGuide) { GuideSheet(kind: .flip7) }
        .alert("Nobody scored this round?", isPresented: $askEmpty) {
            Button("End round") {
                withAnimation(.snappy(duration: 0.25)) { counter.closeRound() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("No cards were entered. Everyone gets 0 points for round \(game.roundNumber).")
        }
        .alert("End the game?", isPresented: $askEnd) {
            Button("End the game", role: .destructive) { counter.clear() }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The points so far are not saved.")
        }
    }
}

/// One player during the game: place, face, total, and what this round brought.
private struct SeatRow: View {
    let name: String
    let photo: Data?
    let total: Int
    /// This round's cards, once entered.
    let hand: Flip7.Hand?
    /// Their place so far: nil until somebody has points.
    let rank: Int?
    let leads: Bool

    var body: some View {
        HStack(spacing: 12) {
            if let rank {
                Text(verbatim: "\(rank)")
                    .display(16)
                    .foregroundStyle(leads ? Theme.crown : Theme.muted)
                    .frame(minWidth: 18)
            }
            Avatar(name: name, photo: photo, size: 44, highlighted: leads)
                .overlay(Circle().strokeBorder(leads ? Theme.crown : .clear, lineWidth: 2))
            VStack(alignment: .leading, spacing: 6) {
                Text(name)
                    .type(16, .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                // How far along to the end of the game.
                PrintMeter(share: CGFloat(total) / CGFloat(Flip7.target), color: leads ? Theme.crown : Theme.forest)
                .accessibilityHidden(true)
            }
            Spacer(minLength: 2)
            chip
            Text(verbatim: "\(total)")
                .display(24)
                .monospacedDigit()
                .frame(minWidth: 46, alignment: .trailing)
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 70)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name + ", ") + Text("\(total) points") + Text(verbatim: ", " + spoken))
        .accessibilityAddTraits(.isButton)
    }

    /// This round: "+23", "Bust", or a plus to tap.
    @ViewBuilder private var chip: some View {
        if let hand {
            Text(hand.bust ? String(localized: "Bust") : "+\(hand.points)")
                .type(14, .bold)
                .monospacedDigit()
                .foregroundStyle(hand.bust ? Theme.warn : Theme.good)
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .background(PrintPlate(face: Theme.well, radius: 9, line: 1.6, ink: hand.bust ? Theme.warn : Theme.good, seed: 65))
        } else {
            PrintDisc(icon: .plus, size: 36)
        }
    }

    private var spoken: String {
        guard let hand else { return String(localized: "cards not entered") }
        return hand.bust ? String(localized: "Bust") : String(localized: "\(hand.points) points this round")
    }
}

// MARK: After the game

private struct CounterResult: View {
    let game: Flip7.Game

    @EnvironmentObject private var counter: CounterStore
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var share = true
    @State private var askDiscard = false

    var body: some View {
        let photos = players.photos
        let scores = game.scoreboard
        let winner = game.winner ?? ""
        LandPage(land: .flip7) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 6) {
                    Avatar(name: winner, photo: photos[winner], size: 96, highlighted: true)
                        .overlay(Circle().strokeBorder(Theme.crown, lineWidth: 3))
                        .overlay(alignment: .top) { Crown(size: 34).offset(y: -26) }
                        .padding(.top, 22)
                        .padding(.bottom, 4)
                    Text("\(winner) won")
                        .display(30)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(scores.places.first?.total ?? 0) points in \(game.rounds.count) rounds")
                        .type(14, .medium)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)

                ScoreRanking(scores: scores, photos: photos)

                Text("Round by round").sectionLabel().padding(.top, 4)
                ScoreTable(scores: scores)

                if party.inParty {
                    Toggle(isOn: $share) {
                        HStack(spacing: 12) {
                            PrintIcon(share ? .people : .lock, size: 22)
                                .foregroundStyle(share ? Theme.accent : Theme.muted)
                                .frame(width: 44, height: 44)
                                .background(Theme.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Share with the party")
                                    .type(15, .semibold)
                                Text(share ? "Everyone in the party sees it and can comment." : "Stays only on this phone.")
                                    .type(12)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                    }
                    .toggleStyle(PrintToggleStyle())
                    .padding(.leading, 10)
                    .padding(.trailing, 14)
                    .padding(.vertical, 8)
                    .frame(minHeight: 64)
                    .card()
                }

                VStack(spacing: 13) {
                    Button(action: save) {
                        PrintLabel("Save to memories", icon: .crown)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Text("A photo and the story can be added to the memory afterwards.")
                        .type(13)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    Button { counter.reopenRound() } label: { PrintLabel("Take back the last round", icon: .undo) }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Close without saving", role: .destructive) { askDiscard = true }
                        .buttonStyle(WarnButtonStyle())
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        .alert("Close without saving?", isPresented: $askDiscard) {
            Button("Close", role: .destructive) { counter.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This game's points will be gone.")
        }
    }

    /// The game becomes a memory, and that memory opens: a photo and a few words can
    /// be added to it there.
    private func save() {
        guard let winner = game.winner else { return }
        let memory = GameMemory(date: Calendar.current.startOfDay(for: Date()), winner: winner, players: game.players)
        memory.kind = .flip7
        memory.scores = game.scoreboard
        context.insert(memory)
        try? context.save()
        party.saved(memory, share: party.inParty && share)
        counter.clear()
        app.memoriesPath = NavigationPath()
        app.tab = .memories
        app.memoriesPath.append(memory)
    }
}
