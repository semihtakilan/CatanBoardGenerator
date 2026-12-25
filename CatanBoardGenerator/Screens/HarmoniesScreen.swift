import SwiftUI
import SwiftData
import BoardCore

/// The score sheet for Harmonies: pick who played, fill in each player's sheet at the
/// end of the game, and the result becomes a memory. It is opened from the games tab.
struct HarmoniesScreen: View {
    @EnvironmentObject private var store: HarmoniesStore

    var body: some View {
        Group {
            if let game = store.game {
                if game.closed {
                    HarmoniesResult(game: game)
                } else {
                    HarmoniesSheets(game: game)
                }
            } else {
                HarmoniesSetup()
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(Text(verbatim: GameKind.harmonies.name))
    }
}

// MARK: Before the scoring

private struct HarmoniesSetup: View {
    @EnvironmentObject private var store: HarmoniesStore
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]

    @State private var picked: Set<String> = []
    @State private var side = Harmonies.Side.river
    @State private var prepared = false

    /// Those picked, in the roster's order.
    private var table: [String] { players.map(\.name).filter(picked.contains) }
    private var ready: Bool { (2...Harmonies.maxPlayers).contains(table.count) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: GameKind.harmonies.symbol)
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 52, height: 52)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Score sheet")
                            .font(.display(22))
                        Text("When the game is over, count what each board holds: trees, mountains, fields, buildings, water and animal cards. The sheet does the sums.")
                            .font(.system(size: 14))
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
                    Text("Which side of the board?").sectionLabel()
                    ChoicePills(options: [(value: Harmonies.Side.river, title: String(localized: "Side A · river")),
                                          (value: Harmonies.Side.islands, title: String(localized: "Side B · islands"))],
                                selection: $side)
                    Text(side == .river ? "Water scores for the longest river." : "Water scores 5 points for every island.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }

                VStack(spacing: 8) {
                    Button("Start scoring") { store.start(players: table, side: side) }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!ready)
                    if !ready {
                        Text("Pick two to four players.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            // The table of the game before: the same group mostly plays again.
            guard !prepared else { return }
            prepared = true
            let roster = Set(players.map(\.name))
            let last = party.visible(memories).first { $0.players != nil }.map { Set($0.table).intersection(roster) } ?? []
            let table = last.count >= 2 ? last : roster
            if table.count <= Harmonies.maxPlayers { picked = table }
        }
    }
}

// MARK: The sheets

/// A seat at the table, for the sheet that takes its counts.
private struct SheetSeat: Identifiable {
    let id: Int
}

private struct HarmoniesSheets: View {
    let game: Harmonies.Game

    @EnvironmentObject private var store: HarmoniesStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var entering: SheetSeat?
    @State private var askEnd = false

    var body: some View {
        let photos = players.photos
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Score sheets")
                        .font(.display(26))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(game.side == .river ? "Side A · river" : "Side B · islands")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 4)

                ForEach(Array(game.players.enumerated()), id: \.offset) { seat, name in
                    Button {
                        entering = SheetSeat(id: seat)
                    } label: {
                        row(name: name, photo: photos[name], sheet: game.sheets[seat])
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("seat.\(seat)")
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Button("Show the result") {
                    withAnimation(.snappy(duration: 0.25)) { store.close() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!game.isComplete)
                if !game.isComplete {
                    Text(game.missing == game.players.count ? String(localized: "Tap a player to fill in their sheet.") : String(localized: "\(game.missing) sheets to go"))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)
            .background(Theme.bg)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        askEnd = true
                    } label: {
                        Label("End the game", systemImage: "xmark")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Game options")
            }
        }
        .sheet(item: $entering) { seat in
            HarmoniesSheetView(seat: seat.id, sheet: game.sheets[seat.id])
        }
        .alert("End the game?", isPresented: $askEnd) {
            Button("End the game", role: .destructive) { store.clear() }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The points so far are not saved.")
        }
    }

    /// One player: face, name, and their total once the sheet is in.
    private func row(name: String, photo: Data?, sheet: Harmonies.Sheet?) -> some View {
        let total = sheet?.total(side: game.side)
        return HStack(spacing: 12) {
            Avatar(name: name, photo: photo, size: 44)
            Text(name)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 2)
            if let total {
                Text(verbatim: "\(total)")
                    .font(.display(24))
                    .monospacedDigit()
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.muted)
            } else {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 30)
                    .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(minHeight: 70)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name + ", ") + (total.map { Text("\($0) points") } ?? Text("sheet not filled in")))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: The result

private struct HarmoniesResult: View {
    let game: Harmonies.Game

    @EnvironmentObject private var store: HarmoniesStore
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var share = true
    @State private var askDiscard = false

    var body: some View {
        let photos = players.photos
        let scores = game.scoreboard
        let winner = game.winner
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 6) {
                    if let winner {
                        Avatar(name: winner, photo: photos[winner], size: 96, highlighted: true)
                            .overlay(Circle().strokeBorder(Theme.crown, lineWidth: 3))
                            .overlay(alignment: .top) { Crown(size: 34).offset(y: -26) }
                            .padding(.top, 22)
                            .padding(.bottom, 4)
                        Text("\(winner) won")
                            .font(.display(30))
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        Text("Level on points")
                            .font(.display(30))
                            .multilineTextAlignment(.center)
                            .padding(.top, 18)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text("\(scores.places.first?.total ?? 0) points")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)

                if game.leaders.count > 1 { tiebreak }

                ScoreRanking(scores: scores, photos: photos, final: winner != nil, winner: winner)

                Text("Line by line").sectionLabel().padding(.top, 4)
                ScoreTable(scores: scores, labels: scores.rowTitles)

                if party.inParty {
                    Toggle(isOn: $share) {
                        HStack(spacing: 12) {
                            Image(systemName: share ? "person.2.fill" : "lock.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(share ? Theme.accent : Theme.muted)
                                .frame(width: 44, height: 44)
                                .background(Theme.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Share with the party")
                                    .font(.system(size: 15, weight: .semibold))
                                Text(share ? "Everyone in the party sees it and can comment." : "Stays only on this phone.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                    }
                    .tint(Theme.switchOn)
                    .padding(.leading, 10)
                    .padding(.trailing, 14)
                    .frame(minHeight: 64)
                    .card()
                }

                VStack(spacing: 10) {
                    Button(action: save) {
                        Label("Save to memories", systemImage: "crown.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(winner == nil)
                    Text(winner == nil ? "Settle who won to save." : "A photo and the story can be added to the memory afterwards.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    Button("Back to the sheets") { store.reopen() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.soft)
                        .frame(minHeight: 44)
                    Button("Close without saving", role: .destructive) { askDiscard = true }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.warn)
                        .frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .alert("Close without saving?", isPresented: $askDiscard) {
            Button("Close", role: .destructive) { store.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This game's points will be gone.")
        }
    }

    /// Players level on points: whoever placed more animal cubes wins. If that is level
    /// too they share the win, and the group names the one the memory records.
    private var tiebreak: some View {
        let stillLevel = game.level
        return VStack(alignment: .leading, spacing: 8) {
            Text("Tiebreak").sectionLabel()
            VStack(alignment: .leading, spacing: 0) {
                Text("Level on points: whoever placed more animal cubes on their board wins.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                ForEach(game.leaders, id: \.self) { seat in
                    let name = game.players[seat]
                    HStack(spacing: 10) {
                        Text(name)
                            .font(.system(size: 16, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        cubeStep("minus", id: "cubes.\(seat).minus", label: String(localized: "One fewer: \(name)"), enabled: game.cubes[seat] > 0) {
                            store.setCubes(game.cubes[seat] - 1, for: seat)
                        }
                        Text(verbatim: "\(game.cubes[seat])")
                            .font(.display(20))
                            .monospacedDigit()
                            .frame(minWidth: 30)
                            .accessibilityLabel(Text("\(name): \(game.cubes[seat]) cubes"))
                        cubeStep("plus", id: "cubes.\(seat).plus", label: String(localized: "One more: \(name)"), enabled: game.cubes[seat] < 60) {
                            store.setCubes(game.cubes[seat] + 1, for: seat)
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 8)
                    .frame(minHeight: 54)
                }
                if stillLevel.count > 1 {
                    Rectangle().fill(Theme.line).frame(height: 1)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Level on cubes too: by the rules they share the win. Pick the name the memory records.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            ForEach(stillLevel, id: \.self) { seat in
                                let name = game.players[seat]
                                let on = game.named == name
                                Button {
                                    store.name(name)
                                } label: {
                                    Text(name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .lineLimit(1)
                                        .foregroundStyle(on ? Theme.onStrong : Theme.soft)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 40)
                                        .background(on ? Theme.strong : Theme.well, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(on ? .isSelected : [])
                                .accessibilityIdentifier("name.\(seat)")
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .card()
        }
    }

    private func cubeStep(_ symbol: String, id: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(enabled ? Theme.accent : Theme.edge)
                .frame(width: 40, height: 40)
                .background(Theme.well, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier(id)
    }

    /// The game becomes a memory, and that memory opens: a photo and a few words can
    /// be added to it there.
    private func save() {
        guard let winner = game.winner else { return }
        let memory = GameMemory(date: Calendar.current.startOfDay(for: Date()), winner: winner, players: game.players)
        memory.kind = .harmonies
        memory.scores = game.scoreboard
        context.insert(memory)
        try? context.save()
        party.saved(memory, share: party.inParty && share)
        store.clear()
        app.memoriesPath = NavigationPath()
        app.tab = .memories
        app.memoriesPath.append(memory)
    }
}
