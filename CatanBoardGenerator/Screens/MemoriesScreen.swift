import SwiftUI
import SwiftData
import BoardCore

/// The picture at the top of a memory: its photo, else its island, else a crown.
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
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]
    @State private var showForm = false

    var body: some View {
        Group {
            if memories.isEmpty {
                empty
            } else {
                list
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

    private var list: some View {
        ScrollView {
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
                        FeaturedCard(memory: latest)
                    }
                    .buttonStyle(.plain)
                }

                if memories.count > 1 {
                    Text("Earlier").sectionLabel().padding(.top, 4)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(memories.dropFirst()) { memory in
                            NavigationLink(value: memory) {
                                SmallCard(memory: memory)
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
}

private struct FeaturedCard: View {
    let memory: GameMemory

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
                    Text(memory.board?.label ?? "")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MemoryVisual(memory: memory, miniPadding: 12)
                .frame(height: 118)
                .frame(maxWidth: .infinity)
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
        .accessibilityLabel("\(memory.date.longDay), winner \(memory.winner)")
    }
}

// MARK: Detail

struct MemoryDetailScreen: View {
    let memory: GameMemory

    @EnvironmentObject private var app: AppState
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var editing = false
    @State private var askDelete = false
    /// Set once delete is confirmed, so the screen stops reading the memory while it leaves.
    @State private var deleted = false

    var body: some View {
        Group {
            if deleted || memory.isDeleted {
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
                Button("Edit") { editing = true }
                    .disabled(deleted)
            }
        }
        .sheet(isPresented: $editing) {
            MemoryFormView(editing: memory, offeredBoard: app.island)
        }
        .alert("Delete this memory?", isPresented: $askDelete) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its photo and note are deleted too, and it no longer counts in the players' statistics. This cannot be undone.")
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MemoryVisual(memory: memory, miniPadding: 22, detailed: true)
                    .frame(height: 250)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        WinnerBadge(name: memory.winner).padding(12)
                    }

                VStack(alignment: .leading, spacing: 8) {
                    Text(memory.date.longDay)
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
                }

                // Memories from before the app asked who played know only the winner, and
                // the badge on the picture already names them.
                if memory.players != nil && memory.table.count > 1 {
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

                Button("Delete memory", role: .destructive) { askDelete = true }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.warn)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.top, 12)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private func delete() {
        deleted = true
        dismiss()
        // Remove it once the screen has gone, so nothing on screen still shows it.
        let target = memory
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            context.delete(target)
            try? context.save()
        }
    }
}
