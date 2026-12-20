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
                .accessibilityLabel("Oyun fotoğrafı")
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
                    .foregroundStyle(Color(hex: 0xCDBB9E))
            }
            .accessibilityHidden(true)
        }
    }
}

/// "1.si · Deniz"
struct WinnerBadge: View {
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            Crown(size: 15, color: Theme.highlight)
            Text("1.si · \(name)")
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
    @Query(sort: \Player.createdAt) private var players: [Player]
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
        .navigationTitle("Anılar")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showForm = true
                } label: {
                    Image(systemName: "plus").fontWeight(.semibold)
                }
                .accessibilityLabel("Yeni anı ekle")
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
            Text("Henüz anı yok")
                .font(.display(26))
                .foregroundStyle(Theme.text)
            Text("İlk oyun bitince kazananı, fotoğrafı ve hikâyesini buraya ekle.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
            Button("İlk anıyı ekle") { showForm = true }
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
                Text("Her oyunun fotoğrafı, hikâyesi ve 1.si.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)

                CupTable(entries: cup, games: memories.count)

                Text("Son oyun").sectionLabel().padding(.top, 4)
                if let latest = memories.first {
                    NavigationLink(value: latest) {
                        FeaturedCard(memory: latest)
                    }
                    .buttonStyle(.plain)
                }

                if memories.count > 1 {
                    Text("Daha eski").sectionLabel().padding(.top, 4)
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

    /// Wins per player, most first; the roster's order breaks ties.
    private var cup: [CupEntry] {
        var wins: [String: Int] = [:]
        for memory in memories { wins[memory.winner, default: 0] += 1 }
        var names = players.map(\.name)
        for memory in memories where !names.contains(memory.winner) { names.append(memory.winner) }
        let best = names.map { wins[$0] ?? 0 }.max() ?? 0
        return names.enumerated()
            .map { (index: $0.offset, name: $0.element, wins: wins[$0.element] ?? 0) }
            .sorted { $0.wins != $1.wins ? $0.wins > $1.wins : $0.index < $1.index }
            .map { CupEntry(name: $0.name, wins: $0.wins, leads: $0.wins > 0 && $0.wins == best) }
    }
}

struct CupEntry: Identifiable {
    let name: String
    let wins: Int
    let leads: Bool
    var id: String { name }
}

private struct CupTable: View {
    let entries: [CupEntry]
    let games: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Kupa tablosu")
                    .font(.display(18))
                Spacer()
                Text("\(games) oyun")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 18) {
                ForEach(entries) { entry in
                    VStack(spacing: 6) {
                        Text(String(entry.name.prefix(1)))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(entry.leads ? Theme.text : Theme.soft)
                            .frame(width: 46, height: 46)
                            .background(entry.leads ? Theme.wheat : Theme.well, in: Circle())
                            .overlay(Circle().strokeBorder(entry.leads ? Theme.crown : .clear, lineWidth: 2))
                            .overlay(alignment: .top) {
                                if entry.leads { Crown(size: 16).offset(y: -12) }
                            }
                        Text(entry.name)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        HStack(spacing: 3) {
                            Crown(size: 11, color: entry.leads ? Theme.crown : Theme.muted)
                            Text("\(entry.wins)")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(entry.leads ? Theme.crown : Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(entry.name): \(entry.wins) galibiyet")
                }
            }
            .padding(.top, 4)
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .card(radius: 20)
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
                    Text(memory.date.longTurkish)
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
                        Text("Aç")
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
        .shadow(color: Theme.chocolate.opacity(0.1), radius: 10, y: 4)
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
                Text(memory.date.longTurkish)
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
        .shadow(color: Theme.chocolate.opacity(0.07), radius: 8, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(memory.date.longTurkish), kazanan \(memory.winner)")
    }
}

// MARK: Detail

struct MemoryDetailScreen: View {
    let memory: GameMemory

    @EnvironmentObject private var app: AppState
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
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
                Button("Düzenle") { editing = true }
                    .disabled(deleted)
            }
        }
        .sheet(isPresented: $editing) {
            MemoryFormView(editing: memory, offeredBoard: app.island)
        }
        .alert("Bu anı silinsin mi?", isPresented: $askDelete) {
            Button("Sil", role: .destructive, action: delete)
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Fotoğrafı, notu ve kupa tablosundaki galibiyeti de silinir. Geri alınamaz.")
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
                    Text(memory.date.longTurkish)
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

                if let board = memory.board {
                    NavigationLink(value: Route.pastBoard(board, memory.date)) {
                        HStack(spacing: 12) {
                            MiniBoard(config: board, padding: 5)
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("O akşamın tahtası")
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

                Button("Anıyı sil", role: .destructive) { askDelete = true }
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
