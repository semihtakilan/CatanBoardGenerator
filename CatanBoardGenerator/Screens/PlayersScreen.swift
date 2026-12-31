import SwiftUI
import SwiftData
import BoardCore

/// "Players": everyone in the group, ranked by their wins: the first three on the village
/// green's stumps, the others in the grass below. A player opens to their own page with
/// their photo, their figures and the games they played.
struct PlayersScreen: View {
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query private var memories: [GameMemory]
    @State private var showForm = false
    /// Which game the standings count: all of them, or one.
    @State private var counted = GameFilter.all

    var body: some View {
        let all = party.visible(memories)
        // The choice is only offered once more than one game has been played.
        let kinds = GameKind.inOrder(Set(all.map(\.kind)))
        let mixed = !players.isEmpty && kinds.count > 1
        // A game whose last memory was deleted is no longer there to count.
        let filter = mixed && GameFilter.choices(kinds).contains(counted) ? counted : .all
        let records = Standings.records(of: players, in: all.filter(filter.counts))
        let leaders = Standings.leaders(records)
        let photos = players.photos
        let places: [Place] = Standings.places(records).compactMap { record, rank in
            guard let player = players.first(where: { $0.name == record.name }) else { return nil }
            return Place(rank: rank, record: record, player: player, photo: photos[record.name], leads: leaders.contains(record.name),
                         me: party.isMe(player), member: party.inParty && player.isShared && player.ownerID != nil)
        }
        return WorldPage(title: Text("Players")) { room in
            let width = room.width
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Games played and games won.")
                            .type(15)
                            .foregroundStyle(Theme.soft)
                        Spacer(minLength: 8)
                        if !players.isEmpty {
                            Text("\(players.count) players")
                                .type(13)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .onPicture()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    if mixed {
                        GameChips(options: GameFilter.choices(kinds).map { (value: $0, title: $0.title, sign: $0.sign, slug: $0.slug) },
                                  selection: Binding(get: { filter }, set: { counted = $0 }))
                    }
                }
                .padding(.horizontal, 20)
                // The hills stand up behind it.
                .zIndex(1)
                green(places, width: width)
            }
            .frame(minHeight: room.height, alignment: .top)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if players.count < Player.rosterLimit {
                    Button {
                        showForm = true
                    } label: {
                        PrintIcon(.plus, size: 20)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Add a new player")
                }
            }
        }
        .sheet(isPresented: $showForm) {
            PlayerFormView()
        }
    }

    /// The village green: the first three on the stumps, everyone else in the grass below.
    private func green(_ places: [Place], width: CGFloat) -> some View {
        // Only those who have played stand on a stump.
        let standing = places.filter { $0.rank != nil }.prefix(3)
        let ranks = standing.map(\.rank)
        let secondUp = ranks.count > 1 && ranks[1] == ranks[0]
        let thirdUp = ranks.count > 2 && ranks[2] == ranks[1]
        let stumps = Podium.stumps(secondUp: secondUp, thirdUp: thirdUp)
        return VStack(spacing: 10) {
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { index in
                    if standing.indices.contains(index) {
                        StumpPlace(place: standing[index], stump: stumps[index], width: width)
                    } else {
                        // Nobody on it yet: the place it is for, cut into the wood.
                        Text(verbatim: "\(index + 1)")
                            .font(.display(width * (index == 0 ? 0.13 : 0.105)))
                            .foregroundStyle(Theme.chocolate.opacity(0.42))
                            .scaleEffect(y: 0.72)
                            .position(x: stumps[index].top.x * width, y: stumps[index].top.y * width)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(width: width, height: Podium.foot * width, alignment: .topLeading)

            VStack(spacing: 10) {
                ForEach(places.dropFirst(standing.count)) { place in
                    NavigationLink(value: place.player) { PlayerRow(place: place) }
                        .buttonStyle(.plain)
                }
                if places.isEmpty { empty }
                PartyCard()
            }
            .padding(.horizontal, 20)
            // With nobody on the stumps, their bark is free.
            .padding(.top, standing.isEmpty ? -0.2 * width : 0)
        }
        .padding(.bottom, 24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(alignment: .top) {
            GeometryReader { land in
                WorldScenes(width: width, end: land.size.height, start: 0, podium: true)
                    .frame(height: land.size.height, alignment: .topLeading)
                    .clipped()
                PodiumLevels(width: width, secondUp: secondUp, thirdUp: thirdUp)
                PodiumGlow(width: width)
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Text("No players yet")
                .display(24)
                .foregroundStyle(Theme.text)
            Text("Add the people at your table and give them photos. Who won how many games shows here.")
                .type(15)
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
            Button("Add the first player") { showForm = true }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 220)
                .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .card(radius: 18)
    }
}

/// A player's place in the standings, with what is shown there.
private struct Place: Identifiable {
    /// Shared by equals; none before the first game.
    let rank: Int?
    let record: PlayerRecord
    let player: Player
    let photo: Data?
    let leads: Bool
    /// This phone's own profile in the party.
    let me: Bool
    /// Somebody's profile in the party.
    let member: Bool

    var id: String { record.name }

    var spoken: Text {
        Text(verbatim: (rank.map { "\($0). " } ?? "") + "\(record.name): \(record.gamesText), \(record.winsText)" + (me ? ", " + String(localized: "You") : member ? ", " + String(localized: "In the party") : ""))
    }
}

/// "You": the mark on this phone's own profile.
private struct MeTag: View {
    var body: some View {
        Text("You")
            .type(11, .bold)
            .foregroundStyle(Theme.onStrong)
            .padding(.horizontal, 7)
            .frame(minHeight: 18)
            .background(HandCut(radius: 6, seed: 9, wobble: 0.4).fill(Theme.strong))
    }
}

/// One of the three stumps: the player stands on it, their name and figures are nailed to
/// its bark.
private struct StumpPlace: View {
    let place: Place
    let stump: Podium.Stump
    let width: CGFloat

    /// Everyone in the first place, not only the one in the middle.
    private var first: Bool { place.rank == 1 }
    private var face: CGFloat { width * (first ? 0.215 : 0.175) }
    private var label: CGFloat { stump.label * width }
    /// Where the player's head is, and where their label is nailed.
    private var top: CGFloat { (stump.top.y + 0.02) * width - face }
    private var nail: CGFloat { (stump.bark + 0.022) * width }

    var body: some View {
        NavigationLink(value: place.player) { standing }
            .buttonStyle(PressStyle())
            // Moved as a whole: a button whose label moves inside it is not found by a tap.
            .offset(x: stump.top.x * width - label / 2, y: top)
    }

    private var standing: some View {
        ZStack(alignment: .top) {
            // Their shadow on the wood.
            Ellipse()
                .fill(Theme.ink.opacity(0.3))
                .frame(width: face * 0.86, height: face * 0.2)
                .offset(y: face * 0.92)
            Avatar(name: place.record.name, photo: place.photo, size: face, highlighted: place.leads)
                .overlay(Circle().strokeBorder(place.leads ? Theme.crown : Theme.blockLine, lineWidth: place.leads ? 3 : 2))
                // The thickness of the token.
                .background(Circle().fill(Theme.blockLine).offset(y: 3))
                .overlay(alignment: .top) {
                    if place.leads { Crown(size: face * 0.36).offset(y: -face * 0.27) }
                }
                .overlay(alignment: .bottom) {
                    if place.me { MeTag().offset(y: 5) }
                }
            VStack(spacing: 1) {
                HStack(spacing: 4) {
                    Text(place.record.name)
                        .display(first ? 18 : 16)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if place.member && !place.me {
                        PrintIcon(.people, size: 13).foregroundStyle(Theme.accent)
                    }
                }
                HStack(spacing: 4) {
                    Crown(size: 13, color: place.record.wins > 0 ? Theme.crown : Theme.edge)
                    Text(verbatim: "\(place.record.wins)")
                        .display(16)
                        .foregroundStyle(place.record.wins > 0 ? Theme.text : Theme.muted)
                }
                Text(place.record.games == 0 ? String(localized: "No games yet") : "\(place.record.gamesText) · \(place.record.rateText)")
                    .type(11, .medium)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(width: label)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .card(radius: 12)
            .overlay(alignment: .topLeading) {
                if let rank = place.rank {
                    Text(verbatim: "\(rank)")
                        .font(.display(13))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 22, height: 22)
                        .background(PrintPlate(face: Theme.accent, side: Theme.accentDeep, depth: 2, radius: 11, line: 1.6, seed: 5))
                        .offset(x: -7, y: -8)
                }
            }
            .offset(y: nail - top)
        }
        .frame(width: label, height: nail - top + 70, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(place.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// Which games the standings count.
enum GameFilter: Hashable {
    case all
    case only(GameKind)

    static func choices(_ kinds: [GameKind]) -> [GameFilter] { [.all] + kinds.map(GameFilter.only) }

    var title: String {
        switch self {
        case .all: return String(localized: "All", comment: "The games filter: every game")
        case .only(let kind): return kind.name
        }
    }

    var sign: GameSign {
        switch self {
        case .all: return .symbol(.grid)
        case .only(let kind): return kind.sign
        }
    }

    var slug: String {
        switch self {
        case .all: return "all"
        case .only(let kind): return kind.slug
        }
    }

    /// The one game looked at.
    var game: GameKind? {
        if case .only(let kind) = self { return kind }
        return nil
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
    let place: Place

    var body: some View {
        let record = place.record
        HStack(spacing: 12) {
            Text(verbatim: place.rank.map(String.init) ?? "–")
                .display(16)
                .foregroundStyle(place.leads ? Theme.crown : Theme.muted)
                .frame(minWidth: 20)
            Avatar(name: record.name, photo: place.photo, size: 50, highlighted: place.leads)
                .overlay(Circle().strokeBorder(place.leads ? Theme.crown : .clear, lineWidth: 2.5))
                .overlay(alignment: .top) {
                    if place.leads { Crown(size: 17).offset(y: -12) }
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record.name)
                        .display(18)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if place.me {
                        MeTag()
                    } else if place.member {
                        PrintIcon(.people, size: 15)
                            .foregroundStyle(Theme.accent)
                            .accessibilityHidden(true)
                    }
                }
                Text(record.games == 0 ? String(localized: "No games yet") : String(localized: "\(record.gamesText) · \(record.rateText) win rate"))
                    .type(13)
                    .foregroundStyle(Theme.muted)
                    .buttonWords(.leading)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Crown(size: 15, color: record.wins > 0 ? Theme.crown : Theme.edge)
                Text(verbatim: "\(record.wins)")
                    .display(19)
                    .foregroundStyle(record.wins > 0 ? Theme.text : Theme.muted)
            }
            PrintIcon(.forward, size: 15)
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 74)
        .card(radius: 18)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(place.spoken)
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
        let rank = Standings.places(records).first { $0.record.name == player.name }?.rank ?? 1
        let leads = Standings.leaders(records).contains(player.name)
        // Their games are found by id: one written under an older name is theirs too.
        let seating = Seating(roster: players)
        let games = memories.filter { $0.result(at: seating).players.contains(player.name) }
        let won = Set(games.filter { $0.result(at: seating).winners.contains(player.name) }.map(\.persistentModelID))
        let lastWin = games.first { won.contains($0.persistentModelID) }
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
                        .display(30)
                    Text(standing(record, rank: rank, leads: leads))
                        .type(14, .medium)
                        .foregroundStyle(Theme.muted)
                    if party.inParty && player.isShared && player.ownerID != nil {
                        PrintLabel(party.isMe(player) ? "Your profile in the party" : "In the party", icon: .people, size: 17)
                            .type(13, .semibold)
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    Figure(icon: .dice, value: "\(record.games)", label: String(localized: "Games"))
                    Figure(icon: .crown, value: "\(record.wins)", label: String(localized: "Wins"))
                    Figure(icon: .target, value: record.rateText, label: String(localized: "Win rate"))
                    Figure(icon: .flame, value: "\(record.bestStreak)", label: String(localized: "Longest streak"))
                }

                if record.streak >= 2 || lastWin != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if record.streak >= 2 {
                            PrintLabel("Won the last \(record.streak) games in a row", icon: .flame, size: 17)
                                .foregroundStyle(Theme.accent)
                        }
                        if let lastWin {
                            PrintLabel("Last win: \(lastWin.date.longDay)", icon: .crown, size: 17)
                                .foregroundStyle(Theme.soft)
                        }
                    }
                    .type(14, .medium)
                    .padding(.horizontal, 2)
                }

                if !games.isEmpty {
                    Text("Their games").sectionLabel().padding(.top, 2)
                    VStack(spacing: 8) {
                        ForEach(games) { memory in
                            NavigationLink(value: memory) {
                                GameRow(memory: memory, won: won.contains(memory.persistentModelID))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // A profile stays while its owner is in the party.
                if party.canDelete(player) {
                    Button("Delete player", role: .destructive) { askDelete = true }
                        .buttonStyle(WarnButtonStyle())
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
    let icon: PrintIcon.Name
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(value)
                    .display(28)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 4)
                PrintIcon(icon, size: 24)
                    .foregroundStyle(icon == .crown ? Theme.crown : Theme.accent)
            }
            Text(label)
                .type(13)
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
                .inkFrame(radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(memory.displayTitle)
                    .type(15, .semibold)
                    .buttonWords(.leading)
                Text(memory.date.longDay)
                    .type(12)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            if won { Crown(size: 18) }
            PrintIcon(.forward, size: 15)
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 68)
        .card()
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ([memory.displayTitle, memory.date.longDay] + (won ? [String(localized: "won")] : [])).joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
    }
}
