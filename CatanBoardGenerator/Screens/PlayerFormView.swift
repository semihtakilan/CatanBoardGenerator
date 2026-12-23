import SwiftUI
import SwiftData
import PhotosUI

/// Add a player, or change one: a name and, if they like, a photo. A new name on an
/// existing player renames them in every memory.
struct PlayerFormView: View {
    private let editing: Player?
    private let originalPhoto: Data?

    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query private var memories: [GameMemory]

    @State private var name: String
    @State private var photo: Data?
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoLoading = false
    @State private var photoFailed = false
    @State private var showCamera = false
    @FocusState private var nameFocused: Bool

    /// Faces are shown small, so they are kept small.
    private static let photoSide: CGFloat = 640

    init(editing: Player? = nil) {
        self.editing = editing
        originalPhoto = editing?.photo
        _name = State(initialValue: editing?.name ?? "")
        _photo = State(initialValue: editing?.photo)
    }

    private var tidy: String { Player.tidy(name) }

    /// Someone else on the roster already has this name.
    private var taken: Bool {
        players.contains { $0.persistentModelID != editing?.persistentModelID && Player.same($0.name, tidy) }
    }

    private var canSave: Bool { !tidy.isEmpty && !taken && !photoLoading }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 18) {
                    photoSection

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Name").sectionLabel()
                        TextField("", text: $name, prompt: Text("Player's name").foregroundColor(Theme.muted))
                            .focused($nameFocused)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onChange(of: name) { _, value in
                                if value.count > Player.nameLimit { name = String(value.prefix(Player.nameLimit)) }
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .card()
                            .accessibilityLabel("Player's name")
                        if taken {
                            Text("There is already a player with this name.")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.warn)
                        }
                    }

                    Button(action: save) {
                        Label("Save player", systemImage: "person.fill.checkmark")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!canSave)
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.bg.ignoresSafeArea())
        .onAppear {
            if editing == nil { nameFocused = true }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            photoLoading = true
            photoFailed = false
            Task {
                let prepared = await PhotoLoader.data(from: item, maxSide: PlayerFormView.photoSide)
                photoLoading = false
                if let prepared { photo = prepared } else { photoFailed = true }
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                photoFailed = false
                photo = image.preparedForStorage(maxSide: PlayerFormView.photoSide)
            }
            .ignoresSafeArea()
        }
    }

    /// Cancel, title and save, drawn the way the memory form draws them.
    private var header: some View {
        ZStack {
            Text(editing == nil ? "New player" : "Edit player")
                .font(.display(18))
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel") { dismiss() }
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

    private var photoSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Avatar(name: tidy.isEmpty ? "?" : tidy, photo: photo, size: 132,
                       label: photo == nil ? String(localized: "No photo added") : String(localized: "The chosen player photo"))
                    .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                    .opacity(photoLoading ? 0.35 : 1)
                if photoLoading { ProgressView() }
            }
            .padding(.top, 10)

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

            if photo != nil {
                Button("Remove photo") { photo = nil }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.warn)
                    .frame(minHeight: 36)
            }
            if photoFailed {
                Text("The photo could not be loaded. Try another one.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.warn)
            }
        }
    }

    private func save() {
        guard canSave else { return }
        if let editing {
            let renamed = editing.rename(to: tidy, in: memories)
            if photo != originalPhoto { editing.photo = photo }
            try? context.save()
            party.saved(editing, isNew: false)
            party.renamed(in: renamed)
        } else {
            let player = Player(name: tidy, photo: photo)
            context.insert(player)
            try? context.save()
            party.saved(player, isNew: true)
        }
        dismiss()
    }
}
