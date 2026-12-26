import SwiftUI
import SwiftData

/// The roster as faces to tick, and a way to add someone new: who played a game, or
/// who is about to.
struct RosterPicker: View {
    /// Everyone offered, in order: the roster, and whoever else the screen knows of.
    let names: [String]
    @Binding var selection: Set<String>
    /// The name field is open from the start: for a phone with no players yet.
    var startsAdding = false

    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var adding = false
    @State private var newName = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var nameFocused: Bool

    var body: some View {
        let photos = players.photos
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 8) {
                ForEach(names, id: \.self) { name in
                    let on = selection.contains(name)
                    Button {
                        if on { selection.remove(name) } else { selection.insert(name) }
                    } label: {
                        HStack(spacing: 8) {
                            Avatar(name: name, photo: photos[name], size: 34, highlighted: on)
                            Text(name)
                                .type(15, .semibold)
                                .wholeName(name)
                            Spacer(minLength: 0)
                            if on {
                                PrintDisc(icon: .check, size: 24, flat: true)
                            } else {
                                PrintPlate(face: Theme.well, radius: 12, line: 1.6, ink: Theme.edge, seed: 5)
                                    .frame(width: 24, height: 24)
                            }
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 10)
                        .padding(.vertical, 4)
                        .frame(minHeight: 52)
                        .card(face: on ? Theme.selected : Theme.card, ink: on ? Theme.accent : Theme.cardLine, line: on ? 2.4 : 1.6)
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Playing: \(name)")
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
                if !adding && players.count < Player.rosterLimit {
                    Button {
                        adding = true
                        nameFocused = true
                    } label: {
                        HStack(spacing: 10) {
                            PrintDisc(icon: .plus, size: 34, face: Theme.well, tint: Theme.soft, flat: true)
                            Text("Add player")
                                .type(15, .semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Theme.soft)
                        .padding(.leading, 8)
                        .padding(.trailing, 12)
                        .padding(.vertical, 4)
                        .frame(minHeight: 52)
                        .emptyPlace()
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            if adding {
                HStack(spacing: 8) {
                    TextField("", text: $newName, prompt: Text("Player's name").foregroundColor(Theme.muted))
                        .focused($nameFocused)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(addPlayer)
                        .onChange(of: newName) { _, value in
                            if value.count > Player.nameLimit { newName = String(value.prefix(Player.nameLimit)) }
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 48)
                        .card(radius: 14)
                        .accessibilityLabel("New player's name")
                    Button("Add", action: addPlayer)
                        .buttonStyle(SmallButtonStyle(strong: true, wide: false))
                        .opacity(Player.tidy(newName).isEmpty ? 0.45 : 1)
                        .disabled(Player.tidy(newName).isEmpty)
                }
            }
        }
        .onAppear {
            if startsAdding { adding = true }
        }
    }

    /// Adds the typed name to the roster and ticks them. A name already on the roster
    /// (whatever its capitals) is just ticked.
    private func addPlayer() {
        let name = Player.tidy(newName)
        guard !name.isEmpty else { return }
        if let existing = players.first(where: { Player.same($0.name, name) }) {
            selection.insert(existing.name)
        } else {
            let player = Player(name: name)
            context.insert(player)
            party.saved(player, isNew: true)
            selection.insert(name)
        }
        newName = ""
        adding = false
        nameFocused = false
    }
}

extension View {
    /// A name in a narrow place: two names stand below each other, and a long one gets
    /// smaller before anything of it is cut off.
    func wholeName(_ name: String) -> some View {
        lineLimit(name.contains(" ") ? 2 : 1)
            .minimumScaleFactor(0.7)
    }
}
