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
    @FocusState private var nameFocused: Bool

    var body: some View {
        let photos = players.photos
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(names, id: \.self) { name in
                    let on = selection.contains(name)
                    Button {
                        if on { selection.remove(name) } else { selection.insert(name) }
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(name: name, photo: photos[name], size: 34, highlighted: on)
                            Text(name)
                                .font(.system(size: 15, weight: .semibold))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 19))
                                .foregroundStyle(on ? Theme.accent : Theme.edge)
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 10)
                        .frame(height: 52)
                        .background(on ? Theme.selected : Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Theme.accent : Theme.line, lineWidth: on ? 2 : 1))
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
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 34, height: 34)
                                .background(Theme.well, in: Circle())
                            Text("Add player")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Theme.soft)
                        .padding(.leading, 8)
                        .padding(.trailing, 12)
                        .frame(height: 52)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.edge, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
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
                        .frame(height: 48)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
                        .accessibilityLabel("New player's name")
                    Button("Add", action: addPlayer)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 18)
                        .frame(height: 48)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
