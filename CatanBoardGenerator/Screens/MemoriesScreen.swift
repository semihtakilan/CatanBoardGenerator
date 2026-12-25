import SwiftUI
import SwiftData
import BoardCore

/// The picture at the top of a memory: its photo, else its scores or its island, else a crown.
struct MemoryVisual: View {
    let memory: GameMemory
    var miniPadding: CGFloat = 14
    /// Large pictures show the island with its real pieces; small ones a plain map.
    var detailed = false

    @EnvironmentObject private var app: AppState

    var body: some View {
        if let data = memory.photo, let image = UIImage(data: data) {
            Color.clear
                .overlay(Image(uiImage: image).resizable().scaledToFill())
                .clipped()
                .accessibilityLabel("Game photo")
        } else if let scores = memory.scores {
            ScoreVisual(scores: scores)
        } else if let board = memory.board {
            if detailed {
                BoardPicture(island: IslandStore.shared.island(for: board), look: app.look)
                    .padding(.vertical, 6)
                    .background(Theme.well)
                    .clipped()
                    .accessibilityHidden(true)
            } else {
                MiniBoard(config: board, padding: miniPadding)
            }
        } else {
            ZStack {
                Theme.well
                Image(systemName: "crown.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.edge)
            }
            .accessibilityHidden(true)
        }
    }
}

/// "Winner · Deniz". It sits on pictures, so it is the same in both appearances.
struct WinnerBadge: View {
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            Crown(size: 15, color: Theme.highlight)
            Text("Winner · \(name)")
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(Theme.chocolate, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1))
    }
}

struct MemoriesScreen: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]
    @Query private var comments: [MemoryComment]
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var showForm = false

    var body: some View {
        // A hidden member's memories are not shown here, nor counted anywhere.
        let shown = party.visible(memories)
        return Group {
            if shown.isEmpty {
                empty
            } else {
                list(shown)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Memories")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showForm = true
                } label: {
                    Image(systemName: "plus").fontWeight(.semibold)
                }
                .accessibilityLabel("Add a new memory")
            }
        }
        .sheet(isPresented: $showForm) {
            MemoryFormView(offeredBoard: app.island)
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.crown)
                .frame(width: 92, height: 92)
                .background(Theme.wheat.opacity(0.3), in: Circle())
                .accessibilityHidden(true)
            Text("No memories yet")
                .font(.display(26))
                .foregroundStyle(Theme.text)
            Text("When the first game ends, add its winner, photo and story here.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
            Button("Add the first memory") { showForm = true }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 220)
                .padding(.top, 8)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func list(_ memories: [GameMemory]) -> some View {
        // How many comments each memory has.
        let counts = party.visible(comments).reduce(into: [String: Int]()) { $0[$1.memoryID, default: 0] += 1 }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Who leads and by how much is on the players tab.
                HStack(alignment: .firstTextBaseline) {
                    Text("Each game's photo, story and winner.")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    Text("\(memories.count) games")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }

                Text("Latest game").sectionLabel().padding(.top, 4)
                if let latest = memories.first {
                    NavigationLink(value: latest) {
                        FeaturedCard(memory: latest, mark: mark(latest, counts), author: party.inParty && latest.isShared ? latest.author(among: players) : nil)
                    }
                    .buttonStyle(.plain)
                }

                if memories.count > 1 {
                    Text("Earlier").sectionLabel().padding(.top, 4)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(memories.dropFirst()) { memory in
                            NavigationLink(value: memory) {
                                SmallCard(memory: memory, mark: mark(memory, counts))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    /// In a party every memory says whose it is: the party's, with its comments, or
    /// this phone's own. Outside one, only memories that kept comments are marked.
    private func mark(_ memory: GameMemory, _ counts: [String: Int]) -> MemoryMark? {
        let count = memory.uuid.flatMap { counts[$0] } ?? 0
        if party.inParty { return MemoryMark(shared: memory.isShared, comments: count) }
        return nil
    }
}

/// What a memory's card says about the party.
struct MemoryMark: Equatable {
    let shared: Bool
    let comments: Int

    /// For VoiceOver, after the card's own words.
    var spoken: String {
        var parts = [shared ? String(localized: "shared with the party") : String(localized: "only on this phone")]
        if comments > 0 { parts.append(String(localized: "\(comments) comments")) }
        return parts.joined(separator: ", ")
    }
}

private struct FeaturedCard: View {
    let memory: GameMemory
    var mark: MemoryMark?
    /// Who added it, for a memory the party shares.
    var author: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MemoryVisual(memory: memory, miniPadding: 20, detailed: true)
                .frame(height: 220)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    Text(memory.date.longDay)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.card.opacity(0.9), in: Capsule())
                        .padding(12)
                }
                .overlay(alignment: .bottomLeading) {
                    WinnerBadge(name: memory.winner).padding(12)
                }
                .overlay(alignment: .topTrailing) {
                    if let mark { ShareMark(shared: mark.shared, comments: mark.comments).padding(12) }
                }
                .overlay(alignment: .bottomTrailing) {
                    GameStamp(kind: memory.kind).padding(14)
                }
            VStack(alignment: .leading, spacing: 6) {
                Text(memory.displayTitle)
                    .font(.display(21))
                if !memory.note.isEmpty {
                    Text(memory.note)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.soft)
                        .lineLimit(3)
                }
                HStack {
                    Text(author.map { String(localized: "Added by \($0)") } ?? memory.board?.label ?? "")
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
    }
}

private struct SmallCard: View {
    let memory: GameMemory
    var mark: MemoryMark?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MemoryVisual(memory: memory, miniPadding: 12)
                .frame(height: 118)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topTrailing) {
                    if let mark { ShareMark(shared: mark.shared, comments: mark.comments).padding(8) }
                }
                .overlay(alignment: .bottomTrailing) {
                    GameStamp(kind: memory.kind, small: true).padding(8)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(memory.date.longDay)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 5) {
                    Crown(size: 13)
                    Text(memory.winner)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Theme.text)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .shadow(color: Theme.shadow.opacity(0.07), radius: 8, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: memory.kind.name + ", ") + Text("\(memory.date.longDay), winner \(memory.winner)") + Text(verbatim: mark.map { ", " + $0.spoken } ?? ""))
    }
}

// MARK: Detail

struct MemoryDetailScreen: View {
    let memory: GameMemory

    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: \MemoryComment.createdAt) private var allComments: [MemoryComment]
    @State private var editing = false
    @State private var askDelete = false
    /// Set once delete is confirmed, so the screen stops reading the memory while it leaves.
    @State private var deleted = false
    /// Counts the comments written here, so the page can follow each one down.
    @State private var sent = 0
    private static let commentsEnd = "comments-end"
    /// A report or a hiding that waits to be confirmed.
    @State private var moderation: Moderation?

    /// Gone, or going: nothing of the memory is read any more.
    private var gone: Bool { deleted || memory.isDeleted }
    /// The party shares it: it can be commented on.
    private var live: Bool { !gone && party.inParty && memory.isShared }
    /// Only whoever added a shared memory changes or deletes it.
    private var mine: Bool { gone || party.canChange(memory) }
    /// Whoever added it was hidden while it was open: it leaves the screen.
    private var hiddenAway: Bool { !gone && !party.shows(memory) }

    var body: some View {
        Group {
            if gone || hiddenAway {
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
                if mine {
                    Button("Edit") { editing = true }
                        .disabled(deleted)
                } else if live && !hiddenAway {
                    // Another member's memory: it can be reported, and its author hidden.
                    Menu {
                        Button {
                            moderation = .report(report)
                        } label: {
                            Label("Report memory", systemImage: "exclamationmark.bubble")
                        }
                        if let author = memory.authorID, party.canHide(author) {
                            Button {
                                moderation = .hide(member: author, name: memory.author(among: players) ?? "")
                            } label: {
                                Label("Hide this member", systemImage: "eye.slash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Memory options")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if live && !hiddenAway { CommentBar(memory: memory) { sent += 1 } }
        }
        .onChange(of: hiddenAway) { _, hidden in
            if hidden { dismiss() }
        }
        .modifier(ModerationAlerts(pending: $moderation))
        // Deleted on another phone of the party while it was open here.
        .onChange(of: gone) { _, gone in
            if gone && !deleted { dismiss() }
        }
        .sheet(isPresented: $editing) {
            MemoryFormView(editing: memory, offeredBoard: app.island)
        }
        .alert("Delete this memory?", isPresented: $askDelete) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(live
                 ? "It is deleted for everyone in the party, with its photo, note and comments. This cannot be undone."
                 : "Its photo and note are deleted too, and it no longer counts in the players' statistics. This cannot be undone.")
        }
    }

    private var content: some View {
        let comments = party.visible(allComments.filter { $0.memoryID == memory.uuid })
        return ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MemoryVisual(memory: memory, miniPadding: 22, detailed: true)
                    .frame(height: 250)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        WinnerBadge(name: memory.winner).padding(12)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        GameStamp(kind: memory.kind).padding(14)
                    }

                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: memory.date.longDay)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    Text(memory.displayTitle)
                        .font(.display(30))
                    if !memory.note.isEmpty {
                        Text(memory.note)
                            .font(.system(size: 15))
                            .lineSpacing(3)
                            .foregroundStyle(Theme.soft)
                    }
                    if party.inParty {
                        Label(sharing, systemImage: memory.isShared ? "person.2.fill" : "lock.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .padding(.top, 2)
                    }
                }

                // Memories from before the app asked who played know only the winner, and
                // the badge on the picture already names them.
                if let scores = memory.scores {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Scores").sectionLabel()
                        ScoreRanking(scores: scores, photos: players.photos, winner: memory.winner)
                        if !scores.rounds.isEmpty {
                            Text(scores.rows == nil ? "Round by round" : "Line by line").sectionLabel().padding(.top, 8)
                            ScoreTable(scores: scores, labels: scores.rowTitles)
                        }
                    }
                    .padding(.top, 4)
                } else if memory.players != nil && memory.table.count > 1 {
                    let photos = players.photos
                    VStack(alignment: .leading, spacing: 8) {
                        Text("At the table").sectionLabel()
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 12) {
                            ForEach(memory.table, id: \.self) { name in
                                FaceCell(name: name, photo: photos[name], size: 52, crowned: name == memory.winner)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(name == memory.winner ? String(localized: "\(name), winner") : name)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                        .card()
                    }
                    .padding(.top, 4)
                }

                if let board = memory.board {
                    NavigationLink(value: Route.pastBoard(board, memory.date)) {
                        HStack(spacing: 12) {
                            MiniBoard(config: board, padding: 5)
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("That night's board")
                                    .font(.display(17))
                                Text(board.label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 14)
                        .frame(minHeight: 64)
                        .card()
                    }
                    .buttonStyle(.plain)
                }

                // After the party the comments stay with the memory, to be read.
                if live || !comments.isEmpty {
                    CommentsSection(memory: memory, comments: comments, players: players, moderation: $moderation)
                        .padding(.top, 4)
                        .id(MemoryDetailScreen.commentsEnd)
                }

                if mine {
                    Button("Delete memory", role: .destructive) { askDelete = true }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.warn)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .padding(.top, 12)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        // A comment just written is shown, not left below the fold.
        .onChange(of: sent) {
            withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(MemoryDetailScreen.commentsEnd, anchor: .bottom) }
        }
        }
    }

    /// "Shared with the party · added by Deniz", or that it is this phone's own.
    private var sharing: String {
        guard memory.isShared else { return String(localized: "Only on this phone") }
        if memory.authorID != nil, memory.authorID == party.me { return String(localized: "Shared with the party · added by you") }
        if let author = memory.author(among: players), !author.isEmpty { return String(localized: "Shared with the party · added by \(author)") }
        return String(localized: "Shared with the party")
    }

    /// What a report of this memory says: its title and its note.
    private var report: PartyReport {
        PartyReport(kind: .memory, member: memory.authorID, name: memory.author(among: players) ?? "", date: memory.date,
                    text: [memory.displayTitle, memory.note].filter { !$0.isEmpty }.joined(separator: "\n"))
    }

    private func delete() {
        deleted = true
        dismiss()
        // Remove it once the screen has gone, so nothing on screen still shows it.
        let target = memory
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            party.deleting(target)
            context.delete(target)
            try? context.save()
        }
    }
}
