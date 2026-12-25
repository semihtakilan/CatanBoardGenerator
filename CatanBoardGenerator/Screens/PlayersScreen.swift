import SwiftUI
import SwiftData
import BoardCore

/// "Players": everyone in the group, ranked by their wins. A player opens to their own
/// page with their photo, their figures and the games they played.
struct PlayersScreen: View {
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query private var memories: [GameMemory]
    @State private var showForm = false
    /// Which game the standings count: all of them, or one.
    @State private var counted = GameFilter.all

    var body: some View {
        Group {
            if players.isEmpty {
                empty
            } else {
                list
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Players")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if players.count < Player.rosterLimit {
                    Button {
                        showForm = true
                    } label: {
                        Image(systemName: "plus").fontWeight(.semibold)
                    }
                    .accessibilityLabel("Add a new player")
                }
            }
        }
        .sheet(isPresented: $showForm) {
            PlayerFormView()
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 36))
                .foregroundStyle(Theme.crown)
                .frame(width: 92, height: 92)
                .background(Theme.wheat.opacity(0.3), in: Circle())
                .accessibilityHidden(true)
            Text("No players yet")
                .font(.display(26))
                .foregroundStyle(Theme.text)
            Text("Add the people at your table and give them photos. Who won how many games shows here.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
            Button("Add the first player") { showForm = true }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 220)
                .padding(.top, 8)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The party is offered here too: a group can start with it.
        .safeAreaInset(edge: .bottom) {
            PartyCard()
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
    }

    private var list: some View {
        let all = party.visible(memories)
        // The choice is only offered once more than one game has been played.
        let kinds = GameKind.inOrder(Set(all.map(\.kind)))
        let mixed = kinds.count > 1
        // A game whose last memory was deleted is no longer there to count.
        let filter = mixed && GameFilter.choices(kinds).contains(counted) ? counted : .all
        let records = Standings.records(of: players, in: all.filter(filter.counts))
        let ranked = Standings.ranked(records)
        let leaders = Standings.leaders(records)
        let photos = players.photos
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                PartyCard()
                    .padding(.bottom, 8)

                HStack(alignment: .firstTextBaseline) {
                    Text("Games played and games won.")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    Text("\(players.count) players")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 6)

                if mixed {
                    GameChips(options: GameFilter.choices(kinds).map { (value: $0, title: $0.title, symbol: $0.symbol, slug: $0.slug) },
                              selection: Binding(get: { filter }, set: { counted = $0 }))
                        .padding(.bottom, 6)
                }

                ForEach(Array(ranked.enumerated()), id: \.element.name) { index, record in
                    if let player = players.first(where: { $0.name == record.name }) {
                        NavigationLink(value: player) {
                            PlayerRow(rank: index + 1, record: record, photo: photos[record.name], leads: leaders.contains(record.name),
                                      me: party.isMe(player), member: party.inParty && player.isShared && player.ownerID != nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }
}

/// Which games the standings count.
enum GameFilter: Hashable {
    case all
    case only(GameKind)

    static func choices(_ kinds: [GameKind]) -> [GameFilter] { [.all] + kinds.map(GameFilter.only) }

    var title: String {
        switch self {
        case .all: return String(localized: "All games")
        case .only(let kind): return kind.name
        }
    }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .only(let kind): return kind.symbol
        }
    }

    var slug: String {
        switch self {
        case .all: return "all"
        case .only(let kind): return kind.slug
        }
    }

    func counts(_ memory: GameMemory) -> Bool {
        switch self {
        case .all: return true
        case .only(let kind): return memory.kind == kind
        }
    }
}

extension PlayerRecord {
    /// "60%", or "%60" in Turkish
    var rateText: String {
        guard let winRate else { return "–" }
        return String(localized: "\(Int((winRate * 100).rounded()))%")
    }

    /// "5 games"
    var gamesText: String { String(localized: "\(games) games") }
    /// "3 wins"
    var winsText: String { String(localized: "\(wins) wins") }
}

private struct PlayerRow: View {
    let rank: Int
    let record: PlayerRecord
    let photo: Data?
    let leads: Bool
    /// This phone's own profile in the party.
    var me = false
    /// Somebody's profile in the party.
    var member = false

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(rank)")
                .font(.display(16))
                .foregroundStyle(leads ? Theme.crown : Theme.muted)
                .frame(width: 20)
            Avatar(name: record.name, photo: photo, size: 50, highlighted: leads)
                .overlay(Circle().strokeBorder(leads ? Theme.crown : .clear, lineWidth: 2.5))
                .overlay(alignment: .top) {
                    if leads { Crown(size: 17).offset(y: -12) }
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record.name)
                        .font(.display(18))
                        .lineLimit(1)
                    if me {
                        Text("You")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.onStrong)
                            .padding(.horizontal, 7)
                            .frame(height: 18)
                            .background(Theme.strong, in: Capsule())
                    } else if member {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.accent)
                            .accessibilityHidden(true)
                    }
                }
                Text(record.games == 0 ? String(localized: "No games yet") : String(localized: "\(record.gamesText) · \(record.rateText) win rate"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Crown(size: 15, color: record.wins > 0 ? Theme.crown : Theme.edge)
                Text(verbatim: "\(record.wins)")
                    .font(.display(19))
                    .foregroundStyle(record.wins > 0 ? Theme.text : Theme.muted)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .frame(minHeight: 74)
        .card(radius: 18)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(rank). \(record.name): \(record.gamesText), \(record.winsText)" + (me ? ", " + String(localized: "You") : member ? ", " + String(localized: "In the party") : "")))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: A player's page

struct PlayerScreen: View {
    let player: Player

    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]
    @State private var editing = false
    @State private var askDelete = false
    /// Set once delete is confirmed, so the screen stops reading the player while it leaves.
    @State private var deleted = false

    var body: some View {
        Group {
            if deleted || player.isDeleted {
                Theme.bg
            } else {
                content
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Another member's profile is theirs to change.
                if deleted || player.isDeleted || party.canChange(player) {
                    Button("Edit") { editing = true }
                        .disabled(deleted)
                }
            }
        }
        .sheet(isPresented: $editing) {
            PlayerFormView(editing: player)
        }
        // Deleted on another phone of the party while their page was open here.
        .onChange(of: player.isDeleted) { _, gone in
            if gone && !deleted { dismiss() }
        }
        .alert("Delete \(deleted ? String(localized: "the player") : player.name)?", isPresented: $askDelete) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(party.inParty && !deleted && !player.isDeleted && player.isShared
                 ? "They leave the roster and the standings for everyone in the party. Their games and name stay in the memories."
                 : "They leave the roster and the standings. Their games and name stay in the memories.")
        }
    }

    private var content: some View {
        // A hidden member's memories count nowhere, as on the players tab.
        let memories = party.visible(self.memories)
        let records = Standings.records(of: players, in: memories)
        let record = records.first { $0.name == player.name } ?? PlayerRecord(name: player.name)
        let rank = (Standings.ranked(records).firstIndex { $0.name == player.name } ?? 0) + 1
        let leads = Standings.leaders(records).contains(player.name)
        let games = memories.filter { $0.table.contains(player.name) }
        let lastWin = games.first { $0.winner == player.name }
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 8) {
                    Avatar(name: player.name, photo: player.photo, size: 128, highlighted: leads,
                           label: player.photo == nil ? String(localized: "No photo added") : String(localized: "The player's photo"))
                        .overlay(Circle().strokeBorder(leads ? Theme.crown : Theme.line, lineWidth: leads ? 4 : 1))
                        .overlay(alignment: .top) {
                            if leads { Crown(size: 40).offset(y: -30) }
                        }
                        .padding(.top, 26)
                    Text(player.name)
                        .font(.display(30))
                    Text(standing(record, rank: rank, leads: leads))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    if party.inParty && player.isShared && player.ownerID != nil {
                        Label(party.isMe(player) ? "Your profile in the party" : "In the party", systemImage: "person.2.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    Figure(value: "\(record.games)", label: String(localized: "Games"))
                    Figure(value: "\(record.wins)", label: String(localized: "Wins"))
                    Figure(value: record.rateText, label: String(localized: "Win rate"))
                    Figure(value: "\(record.bestStreak)", label: String(localized: "Longest streak"))
                }

                if record.streak >= 2 || lastWin != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if record.streak >= 2 {
                            Label("Won the last \(record.streak) games in a row", systemImage: "flame.fill")
                                .foregroundStyle(Theme.accent)
                        }
                        if let lastWin {
                            Label("Last win: \(lastWin.date.longDay)", systemImage: "crown.fill")
                                .foregroundStyle(Theme.soft)
                        }
                    }
                    .font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 2)
                }

                if !games.isEmpty {
                    Text("Their games").sectionLabel().padding(.top, 2)
                    VStack(spacing: 8) {
                        ForEach(games) { memory in
                            NavigationLink(value: memory) {
                                GameRow(memory: memory, won: memory.winner == player.name)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // A profile stays while its owner is in the party.
                if party.canDelete(player) {
                    Button("Delete player", role: .destructive) { askDelete = true }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.warn)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .padding(.top, 8)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    private func standing(_ record: PlayerRecord, rank: Int, leads: Bool) -> String {
        if record.games == 0 { return String(localized: "Has not played yet") }
        if leads { return String(localized: "Leads the standings") }
        return String(localized: "Ranked #\(rank)")
    }

    private func delete() {
        deleted = true
        dismiss()
        // Remove them once the screen has gone, so nothing on screen still shows them.
        let target = player
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            party.deleting(target)
            context.delete(target)
            try? context.save()
        }
    }
}

/// One figure on a player's page: "3" over "Wins".
private struct Figure: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.display(28))
                .foregroundStyle(Theme.text)
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(value)"))
    }
}

/// One of a player's games: its picture, its title and day, and a crown if they won it.
private struct GameRow: View {
    let memory: GameMemory
    let won: Bool

    var body: some View {
        HStack(spacing: 12) {
            MemoryVisual(memory: memory, miniPadding: 5)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(memory.displayTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                Text(memory.date.longDay)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            if won { Crown(size: 18) }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(minHeight: 68)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ([memory.displayTitle, memory.date.longDay] + (won ? [String(localized: "won")] : [])).joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
    }
}
