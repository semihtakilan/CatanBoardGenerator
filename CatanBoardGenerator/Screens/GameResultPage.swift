import SwiftUI
import SwiftData
import BoardCore

/// The end of a counted game: who won, everyone's place, the points, and the way into the
/// memories.
struct GameResultPage<Extra: View>: View {
    let kind: GameKind
    let land: GameLand
    let scores: Scoreboard
    /// Everyone who won. Empty while it is not settled.
    let winners: [String]
    /// A line under the winner: "−101 points in 11 hands".
    let summary: String
    /// The heading over the table of points.
    let tableTitle: LocalizedStringKey
    /// The way back into the game.
    let back: (title: LocalizedStringKey, icon: PrintIcon.Name, action: () -> Void)
    /// The game is saved or given up.
    let clear: () -> Void
    /// What a game wants to add between the winner and the places.
    @ViewBuilder var extra: Extra

    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var share = true
    @State private var askDiscard = false

    var body: some View {
        let photos = players.photos
        LandPage(land: land) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 6) {
                    HStack(spacing: 18) {
                        ForEach(winners, id: \.self) { name in
                            Avatar(name: name, photo: photos[name], size: winners.count > 2 ? 64 : 96, highlighted: true)
                                .overlay(Circle().strokeBorder(Theme.crown, lineWidth: 3))
                                .overlay(alignment: .top) { Crown(size: winners.count > 2 ? 24 : 34).offset(y: winners.count > 2 ? -19 : -26) }
                        }
                    }
                    .padding(.top, 22)
                    .padding(.bottom, 4)
                    Text("\(winners.formatted(.list(type: .and))) won")
                        .display(30)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: summary)
                        .type(14, .medium)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)

                extra

                ScoreRanking(scores: scores, photos: photos)

                Text(tableTitle).sectionLabel().padding(.top, 4)
                ScoreTable(scores: scores, labels: scores.rowTitles)

                if party.inParty { sharing }

                VStack(spacing: 13) {
                    Button(action: save) {
                        PrintLabel("Save to memories", icon: .crown)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Text("A photo and the story can be added to the memory afterwards.")
                        .type(13)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    Button(action: back.action) { PrintLabel(back.title, icon: back.icon) }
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
            Button("Close", role: .destructive, action: clear)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This game's points will be gone.")
        }
    }

    private var sharing: some View {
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

    /// The game becomes a memory, and that memory opens: a photo and a few words can be
    /// added to it there.
    private func save() {
        guard let winner = winners.first else { return }
        let memory = GameMemory(date: Calendar.current.startOfDay(for: Date()), winner: winner, players: scores.players)
        memory.kind = kind
        memory.scores = scores
        context.insert(memory)
        try? context.save()
        party.saved(memory, share: party.inParty && share)
        clear()
        app.memoriesPath = NavigationPath()
        app.tab = .memories
        app.memoriesPath.append(memory)
    }
}
