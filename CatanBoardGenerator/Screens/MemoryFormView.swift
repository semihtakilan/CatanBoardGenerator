import SwiftUI
import SwiftData
import PhotosUI
import BoardCore

/// Add a memory, or edit one. Only the winner is required.
struct MemoryFormView: View {
    private let editing: GameMemory?
    /// The island this memory can carry: its own when editing, otherwise tonight's.
    private let board: IslandConfig?
    private let onSaved: () -> Void

    private struct Draft: Equatable {
        var title = ""
        var note = ""
        var winner: String?
        var date = Date()
        var photo: Data?
        var attach = false
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]

    @State private var draft: Draft
    private let original: Draft
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoLoading = false
    @State private var photoFailed = false
    @State private var showCamera = false
    @State private var askDiscard = false
    @State private var adding = false
    @State private var newName = ""
    @FocusState private var nameFocused: Bool

    private static let maxPlayers = 8

    init(editing: GameMemory? = nil, offeredBoard: IslandConfig? = nil, onSaved: @escaping () -> Void = {}) {
        self.editing = editing
        self.onSaved = onSaved
        let board = editing?.board ?? offeredBoard
        self.board = board
        let start = Draft(
            title: editing?.title ?? "",
            note: editing?.note ?? "",
            winner: editing?.winner,
            date: editing?.date ?? Calendar.current.startOfDay(for: Date()),
            photo: editing?.photo,
            attach: editing.map { $0.board != nil } ?? (board != nil)
        )
        self.original = start
        _draft = State(initialValue: start)
    }

    private var dirty: Bool { draft != original }

    /// The roster, plus this memory's winner if they are no longer on it.
    private var names: [String] {
        var all = players.map(\.name)
        if let winner = draft.winner, !all.contains(winner) { all.append(winner) }
        return all
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    photoSection
                    winnerSection
                    field("Başlık") {
                        TextField("", text: $draft.title, prompt: Text("Bu oyuna bir isim ver (isteğe bağlı)").foregroundColor(Theme.muted))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .card()
                    }
                    field("Not") {
                        TextField("", text: $draft.note, prompt: Text("Bu oyunun hikâyesi… kim kimi soydu, hangi zar her şeyi değiştirdi?").foregroundColor(Theme.muted), axis: .vertical)
                            .lineLimit(3...8)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .card()
                    }
                    DatePicker("Tarih", selection: $draft.date, in: ...Date(), displayedComponents: .date)
                        .font(.system(size: 15, weight: .semibold))
                        .environment(\.locale, Locale(identifier: "tr_TR"))
                        .padding(.leading, 14)
                        .padding(.trailing, 8)
                        .frame(minHeight: 56)
                        .card()

                    if let board {
                        Toggle(isOn: $draft.attach) {
                            HStack(spacing: 12) {
                                MiniBoard(config: board, padding: 5)
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("O akşamın tahtasını ekle")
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

                    VStack(spacing: 8) {
                        Button(action: save) {
                            Label("Anıyı kaydet", systemImage: "crown.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(draft.winner == nil)
                        if draft.winner == nil {
                            Text("Kaydetmek için kazananı seç.")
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
        .alert("Kaydetmeden çıkılsın mı?", isPresented: $askDiscard) {
            Button("Çık", role: .destructive) { dismiss() }
            Button("Düzenlemeye dön", role: .cancel) {}
        } message: {
            Text("Yazdıkların bu anıya kaydedilmeyecek.")
        }
        .interactiveDismissDisabled(dirty)
        .onAppear {
            if players.isEmpty && draft.winner == nil { adding = true }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            photoLoading = true
            photoFailed = false
            Task {
                // Large photos take a moment to fetch and shrink; keep that off the screen's thread.
                let prepared = await Task.detached(priority: .userInitiated) { () -> Data? in
                    guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return nil }
                    return image.preparedForStorage()
                }.value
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
            Text(editing == nil ? "Yeni anı" : "Anıyı düzenle")
                .font(.display(18))
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Vazgeç") {
                    if dirty { askDiscard = true } else { dismiss() }
                }
                .font(.system(size: 17))
                .foregroundStyle(Theme.muted)
                .frame(minHeight: 44)
                Spacer()
                Button("Kaydet", action: save)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .opacity(draft.winner == nil ? 0.45 : 1)
                    .disabled(draft.winner == nil)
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

    private var photoSection: some View {
        VStack(spacing: 10) {
            if let data = draft.photo, let image = UIImage(data: data) {
                Color.clear
                    .frame(height: 196)
                    .frame(maxWidth: .infinity)
                    .overlay(Image(uiImage: image).resizable().scaledToFill())
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityLabel("Seçilen oyun fotoğrafı")
                Button("Fotoğrafı kaldır") { draft.photo = nil }
                    .buttonStyle(SmallButtonStyle())
            } else {
                VStack(spacing: 8) {
                    if photoLoading {
                        ProgressView()
                        Text("Fotoğraf yükleniyor…")
                            .font(.system(size: 13))
                    } else {
                        Image(systemName: "photo")
                            .font(.system(size: 26))
                        Text("Oyun fotoğrafı")
                            .font(.system(size: 13))
                    }
                }
                .foregroundStyle(Theme.muted)
                .frame(height: 196)
                .frame(maxWidth: .infinity)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(hex: 0xCDBB9E), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(photoLoading ? "Fotoğraf yükleniyor" : "Fotoğraf eklenmedi")

                HStack(spacing: 10) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            showCamera = true
                        } label: {
                            Label("Fotoğraf çek", systemImage: "camera")
                        }
                        .buttonStyle(SmallButtonStyle())
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Galeriden seç", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(SmallButtonStyle())
                }
                .disabled(photoLoading)
                .opacity(photoLoading ? 0.5 : 1)

                if photoFailed {
                    Text("Fotoğraf yüklenemedi. Başka bir fotoğraf dene.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.warn)
                }
            }
        }
    }

    private var winnerSection: some View {
        field("Kim kazandı?") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(names, id: \.self) { name in
                    let on = draft.winner == name
                    Button {
                        draft.winner = name
                    } label: {
                        HStack(spacing: 10) {
                            Text(String(name.prefix(1)))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(on ? Theme.text : Theme.soft)
                                .frame(width: 34, height: 34)
                                .background(on ? Theme.wheat : Theme.well, in: Circle())
                            Text(name)
                                .font(.system(size: 15, weight: .semibold))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if on { Crown(size: 16) }
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 12)
                        .frame(height: 52)
                        .background(on ? Theme.selected : Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Theme.accent : Theme.line, lineWidth: on ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                if !adding && players.count < MemoryFormView.maxPlayers {
                    Button {
                        adding = true
                        nameFocused = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 34, height: 34)
                                .background(Theme.well, in: Circle())
                            Text("Oyuncu ekle")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Theme.soft)
                        .padding(.leading, 8)
                        .padding(.trailing, 12)
                        .frame(height: 52)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: 0xCDBB9E), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            if adding {
                HStack(spacing: 8) {
                    TextField("", text: $newName, prompt: Text("Oyuncunun adı").foregroundColor(Theme.muted))
                        .focused($nameFocused)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(addPlayer)
                        .onChange(of: newName) { _, value in
                            if value.count > 16 { newName = String(value.prefix(16)) }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: 0xCDBB9E), lineWidth: 1))
                        .accessibilityLabel("Yeni oyuncunun adı")
                    Button("Ekle", action: addPlayer)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 18)
                        .frame(height: 48)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .opacity(cleanedName.isEmpty ? 0.45 : 1)
                        .disabled(cleanedName.isEmpty)
                }
            }
        }
    }

    // MARK: Actions

    private var cleanedName: String {
        newName.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Adds the typed name to the roster and picks them as the winner. A name already
    /// on the roster (whatever its capitals) just gets picked.
    private func addPlayer() {
        let turkish = Locale(identifier: "tr_TR")
        var name = cleanedName
        guard !name.isEmpty else { return }
        name = name.prefix(1).uppercased(with: turkish) + name.dropFirst()
        if let existing = players.first(where: { $0.name.lowercased(with: turkish) == name.lowercased(with: turkish) }) {
            draft.winner = existing.name
        } else {
            context.insert(Player(name: name))
            draft.winner = name
        }
        newName = ""
        adding = false
        nameFocused = false
    }

    private func save() {
        guard let winner = draft.winner else { return }
        let day = Calendar.current.startOfDay(for: draft.date)
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let attached = draft.attach ? board : nil
        if let editing {
            editing.date = day
            editing.winner = winner
            editing.title = title
            editing.note = note
            editing.photo = draft.photo
            editing.board = attached
        } else {
            context.insert(GameMemory(date: day, winner: winner, title: title, note: note, photo: draft.photo, board: attached))
        }
        try? context.save()
        dismiss()
        onSaved()
    }
}

private struct SmallButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.chocolate)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: 0xCDBB9E), lineWidth: 1.5))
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
private struct CameraPicker: UIViewControllerRepresentable {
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
