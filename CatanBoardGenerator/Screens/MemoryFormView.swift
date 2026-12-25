import SwiftUI
import SwiftData
import PhotosUI
import BoardCore

/// Add a memory, or edit one. It starts with the game; only the winner is required, and
/// who else was at the table comes filled in from the game before.
struct MemoryFormView: View {
    private let editing: GameMemory?
    /// The island this memory can carry: its own when editing, otherwise tonight's.
    private let board: IslandConfig?
    /// The game a new memory is about, when whoever opens the form knows it.
    private let preset: GameKind?
    private let onSaved: () -> Void

    /// What the row of games offers: a game, or a new one to be named.
    private enum Pick: Hashable {
        case kind(GameKind)
        case new
    }

    private struct Draft: Equatable {
        var pick = Pick.kind(.catan)
        /// The name of a game typed in here.
        var newGame = ""
        var title = ""
        var note = ""
        var winner: String?
        /// Everyone at the table.
        var players: Set<String> = []
        var date = Date()
        var photo: Data?
        var attach = false
        /// Shared with the party. Only asked in a party.
        var share = false
    }

    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]

    @State private var draft: Draft
    /// The draft as the form opened, to tell whether anything was changed.
    @State private var original: Draft
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoLoading = false
    @State private var photoFailed = false
    @State private var showCamera = false
    @State private var askDiscard = false
    init(editing: GameMemory? = nil, offeredBoard: IslandConfig? = nil, game: GameKind? = nil, onSaved: @escaping () -> Void = {}) {
        self.editing = editing
        self.preset = game
        self.onSaved = onSaved
        // A counted card game was not played on an island: there is no board to offer.
        let board = editing?.scoreData != nil ? editing?.board : (editing?.board ?? offeredBoard)
        self.board = board
        let start = Draft(
            pick: .kind(editing?.kind ?? game ?? .catan),
            title: editing?.title ?? "",
            note: editing?.note ?? "",
            winner: editing?.winner,
            players: Set(editing?.table ?? []),
            date: editing?.date ?? Calendar.current.startOfDay(for: Date()),
            photo: editing?.photo,
            attach: editing.map { $0.board != nil } ?? (board != nil),
            share: editing?.isShared ?? false
        )
        _original = State(initialValue: start)
        _draft = State(initialValue: start)
    }

    private var dirty: Bool { draft != original }

    /// A counted game: its game, its table and its winner are the scores' own.
    private var counted: Bool { editing?.scoreData != nil }

    /// The game as it will be saved.
    private var kind: GameKind {
        switch draft.pick {
        case .kind(let kind): return kind
        case .new: return .other(draft.newGame.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// A new game needs its name.
    private var unnamed: Bool { draft.pick == .new && draft.newGame.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canSave: Bool { draft.winner != nil && !unnamed }

    /// The games to pick from: those with a tool of their own, those the group has
    /// memories of, and one more to name on the spot.
    private var picks: [(value: Pick, title: String, symbol: String, slug: String)] {
        var kinds: Set<GameKind> = [.catan, .flip7, .harmonies]
        for memory in party.visible(memories) { kinds.insert(memory.kind) }
        if case .kind(let chosen) = draft.pick { kinds.insert(chosen) }
        return GameKind.inOrder(kinds).map { (value: Pick.kind($0), title: $0.name, symbol: $0.symbol, slug: $0.slug) }
            + [(value: Pick.new, title: String(localized: "Another game"), symbol: "plus", slug: "new")]
    }

    /// The roster, plus anyone in this memory who is no longer on it.
    private var names: [String] {
        var all = players.map(\.name)
        let extra = draft.players.union(draft.winner.map { [$0] } ?? []).subtracting(all)
        all.append(contentsOf: extra.sorted())
        return all
    }

    /// Those at the table, in the roster's order.
    private var table: [String] { names.filter(draft.players.contains) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // A counted game keeps its game, its table and its winner: the scores name them.
                    if !counted { gameSection }
                    photoSection
                    if !counted {
                        playersSection
                        winnerSection
                    }
                    field(String(localized: "Title")) {
                        TextField("", text: $draft.title, prompt: Text("Give this game a name (optional)").foregroundColor(Theme.muted))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .card()
                    }
                    field(String(localized: "Note")) {
                        TextField("", text: $draft.note, prompt: Text(kind == .catan ? "The story of this game… who robbed whom, which roll changed everything?" : "The story of this game… the best move, the unluckiest moment?").foregroundColor(Theme.muted), axis: .vertical)
                            .lineLimit(3...8)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .card()
                    }
                    DatePicker("Date", selection: $draft.date, in: ...Date(), displayedComponents: .date)
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.leading, 14)
                        .padding(.trailing, 8)
                        .frame(minHeight: 56)
                        .card()

                    // Only a night of Catan was played on an island.
                    if let board, kind == .catan {
                        Toggle(isOn: $draft.attach) {
                            HStack(spacing: 12) {
                                MiniBoard(config: board, padding: 5)
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Attach that night's board")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text(board.label)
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

                    if party.inParty {
                        Toggle(isOn: $draft.share) {
                            HStack(spacing: 12) {
                                Image(systemName: draft.share ? "person.2.fill" : "lock.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(draft.share ? Theme.accent : Theme.muted)
                                    .frame(width: 44, height: 44)
                                    .background(Theme.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Share with the party")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text(draft.share ? "Everyone in the party sees it and can comment." : "Stays only on this phone.")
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

                    VStack(spacing: 8) {
                        Button(action: save) {
                            Label("Save memory", systemImage: "crown.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!canSave)
                        if !canSave {
                            Text(unnamed ? "Write the game's name to save." : "Pick the winner to save.")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.bg.ignoresSafeArea())
        // An alert rather than an action sheet: it shows both choices on every system.
        .alert("Leave without saving?", isPresented: $askDiscard) {
            Button("Leave", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("What you wrote will not be saved to this memory.")
        }
        .interactiveDismissDisabled(dirty)
        .onAppear {
            // A new memory is most likely about the game played last.
            if editing == nil && preset == nil && draft == original, let last = party.visible(memories).first {
                draft.pick = .kind(last.kind)
                original = draft
            }
            // In a party a new memory is the party's, unless switched off.
            if editing == nil && draft == original && party.inParty {
                draft.share = true
                original = draft
            }
            // A new memory starts with the table of the game before: the same group mostly
            // plays again. Before any such game, with everyone on the roster.
            if editing == nil && draft == original && draft.players.isEmpty {
                let roster = Set(players.map(\.name))
                let last = party.visible(memories).first { $0.players != nil }.map { Set($0.table).intersection(roster) } ?? []
                draft.players = last.isEmpty ? roster : last
                original = draft
            }
        }
        // Whoever leaves the table cannot have won.
        .onChange(of: draft.players) { _, seated in
            if let winner = draft.winner, !seated.contains(winner) { draft.winner = nil }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            photoLoading = true
            photoFailed = false
            Task {
                let prepared = await PhotoLoader.data(from: item)
                photoLoading = false
                if let prepared { draft.photo = prepared } else { photoFailed = true }
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                photoFailed = false
                draft.photo = image.preparedForStorage()
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Sections

    /// Cancel, title and save. Drawn by the form itself rather than left to the system's
    /// bar, so the two buttons sit in the same place on every device.
    private var header: some View {
        ZStack {
            Text(editing == nil ? "New memory" : "Edit memory")
                .font(.display(18))
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel") {
                    if dirty { askDiscard = true } else { dismiss() }
                }
                .font(.system(size: 17))
                .foregroundStyle(Theme.muted)
                .frame(minHeight: 44)
                Spacer()
                Button("Save", action: save)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .opacity(canSave ? 1 : 0.45)
                    .disabled(!canSave)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 2)
        .background(Theme.bg)
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).sectionLabel()
            content()
        }
    }

    /// "Which game?": the games as chips; another game is named on the spot.
    private var gameSection: some View {
        field(String(localized: "Which game?")) {
            GameChips(options: picks, selection: $draft.pick)
            if draft.pick == .new {
                TextField("", text: $draft.newGame, prompt: Text("The game's name").foregroundColor(Theme.muted))
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .card()
                    .accessibilityLabel("The game's name")
            }
        }
    }

    private var photoSection: some View {
        VStack(spacing: 10) {
            if let data = draft.photo, let image = UIImage(data: data) {
                Color.clear
                    .frame(height: 196)
                    .frame(maxWidth: .infinity)
                    .overlay(Image(uiImage: image).resizable().scaledToFill())
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityLabel("The chosen game photo")
                Button("Remove photo") { draft.photo = nil }
                    .buttonStyle(SmallButtonStyle())
            } else {
                VStack(spacing: 8) {
                    if photoLoading {
                        ProgressView()
                        Text("Loading photo…")
                            .font(.system(size: 13))
                    } else {
                        Image(systemName: "photo")
                            .font(.system(size: 26))
                        Text("Game photo")
                            .font(.system(size: 13))
                    }
                }
                .foregroundStyle(Theme.muted)
                .frame(height: 196)
                .frame(maxWidth: .infinity)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.edge, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(photoLoading ? "Loading photo" : "No photo added")

                HStack(spacing: 10) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            showCamera = true
                        } label: {
                            Label("Take a photo", systemImage: "camera")
                        }
                        .buttonStyle(SmallButtonStyle())
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Choose from library", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(SmallButtonStyle())
                }
                .disabled(photoLoading)
                .opacity(photoLoading ? 0.5 : 1)

                if photoFailed {
                    Text("The photo could not be loaded. Try another one.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.warn)
                }
            }
        }
    }

    /// "Who played?": the roster, each name tapped in or out of the game.
    private var playersSection: some View {
        field(String(localized: "Who played?")) {
            RosterPicker(names: names, selection: $draft.players, startsAdding: players.isEmpty && original.winner == nil)
        }
    }

    /// "Who won?": the faces at the table; a tap crowns one.
    private var winnerSection: some View {
        let photos = players.photos
        return field(String(localized: "Who won?")) {
            if table.isEmpty {
                Text("Pick who played first.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .card()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 12) {
                    ForEach(table, id: \.self) { name in
                        let on = draft.winner == name
                        Button {
                            draft.winner = name
                        } label: {
                            FaceCell(name: name, photo: photos[name], size: 54, crowned: on)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Winner: \(name)")
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 12)
                .card()
            }
        }
    }

    // MARK: Actions

    private func save() {
        guard canSave, let winner = draft.winner else { return }
        let day = Calendar.current.startOfDay(for: draft.date)
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = self.kind
        let attached = draft.attach && kind == .catan ? board : nil
        // The winner sits at the table whether ticked or not.
        let seated = names.filter { draft.players.contains($0) || $0 == winner }
        let memory: GameMemory
        if let editing {
            memory = editing
            editing.date = day
            editing.winner = winner
            editing.players = seated
            editing.title = title
            editing.note = note
            if editing.photo != draft.photo { editing.photo = draft.photo }
            editing.board = attached
            if !counted && editing.kind != kind { editing.kind = kind }
        } else {
            memory = GameMemory(date: day, winner: winner, players: seated, title: title, note: note, photo: draft.photo, board: attached)
            memory.kind = kind
            context.insert(memory)
        }
        try? context.save()
        party.saved(memory, share: draft.share)
        dismiss()
        onSaved()
    }
}

struct SmallButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.strong)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension UIImage {
    /// A JPEG no larger than 1600 px on its long side: plenty for a phone screen,
    /// and small enough that a long list of memories stays light.
    func preparedForStorage(maxSide: CGFloat = 1600) -> Data? {
        let longest = max(size.width, size.height)
        guard longest > 0 else { return nil }
        let ratio = min(1, maxSide / longest)
        let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.82)
    }
}

/// The system camera.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
