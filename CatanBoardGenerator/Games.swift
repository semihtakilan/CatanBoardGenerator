import SwiftUI
import BoardCore

/// The game a memory is about. The names say which game a tool or a memory is for;
/// the app is not made by, or tied to, the makers of these games.
enum GameKind: Hashable {
    case catan
    case flip7
    case harmonies
    /// Any other game, by the name the group gave it.
    case other(String)

    /// From what a memory keeps. Nothing kept is Catan: every memory from before the
    /// app knew other games was a night on the island.
    init(stored: String?) {
        guard let stored, stored != "catan" else {
            self = .catan
            return
        }
        if stored == Flip7.id {
            self = .flip7
        } else if stored == Harmonies.id {
            self = .harmonies
        } else if stored.hasPrefix(GameKind.otherPrefix) {
            self = .other(String(stored.dropFirst(GameKind.otherPrefix.count)))
        } else {
            self = .other(stored)
        }
    }

    private static let otherPrefix = "other:"

    /// What a memory keeps.
    var stored: String? {
        switch self {
        case .catan: return nil
        case .flip7: return Flip7.id
        case .harmonies: return Harmonies.id
        case .other(let name): return GameKind.otherPrefix + name
        }
    }

    var name: String {
        switch self {
        case .catan: return "Catan"
        case .flip7: return "Flip 7"
        case .harmonies: return "Harmonies"
        case .other(let name): return name.isEmpty ? String(localized: "Another game") : name
        }
    }

    /// The name in capitals, as a stamp prints it. A game's own name keeps its letters
    /// whatever the phone's language; a name the group typed follows the language.
    var capitals: String {
        switch self {
        case .catan, .flip7, .harmonies: return name.uppercased(with: Locale(identifier: "en"))
        case .other: return name.uppercased(with: .current)
        }
    }

    var symbol: String {
        switch self {
        case .catan: return "hexagon.fill"
        case .flip7: return "square.stack.fill"
        case .harmonies: return "leaf.fill"
        case .other: return "dice.fill"
        }
    }

    /// The stamp's ink.
    var ink: Color {
        switch self {
        case .catan: return Theme.accent
        case .flip7: return Color(light: 0x1F5E8C, dark: 0x7DB9E6)
        case .harmonies: return Color(light: 0x7A4E9C, dark: 0xC3A0E0)
        case .other: return Theme.good
        }
    }

    /// Short and plain, for test hooks.
    var slug: String {
        switch self {
        case .catan: return "catan"
        case .flip7: return "flip7"
        case .harmonies: return "harmonies"
        case .other: return "other"
        }
    }

    /// The games with a tool of their own first, then the others by name.
    static func inOrder(_ kinds: Set<GameKind>) -> [GameKind] {
        kinds.sorted { a, b in
            func rank(_ kind: GameKind) -> Int {
                switch kind {
                case .catan: return 0
                case .flip7: return 1
                case .harmonies: return 2
                case .other: return 3
                }
            }
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}

extension GameMemory {
    /// Which game it was.
    var kind: GameKind {
        get { GameKind(stored: game) }
        set { game = newValue.stored }
    }
}

/// The game's name as an ink stamp: on a memory's picture it says at a glance which game
/// the night was. It sits on paper of its own, so it reads on any photo.
struct GameStamp: View {
    let kind: GameKind
    var small = false

    var body: some View {
        HStack(spacing: small ? 4 : 5) {
            Image(systemName: kind.symbol)
                .font(.system(size: small ? 9 : 11, weight: .bold))
            Text(verbatim: kind.capitals)
                .font(.system(size: small ? 10 : 12, weight: .heavy))
                .kerning(small ? 0.9 : 1.3)
                .lineLimit(1)
        }
        .foregroundStyle(kind.ink)
        .padding(.horizontal, small ? 7 : 10)
        .padding(.vertical, small ? 4 : 6)
        .background(Theme.card.opacity(0.95), in: RoundedRectangle(cornerRadius: small ? 6 : 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: small ? 6 : 8, style: .continuous).strokeBorder(kind.ink, lineWidth: small ? 1.25 : 1.75))
        // A second, thinner line inside: the double frame of a rubber stamp.
        .overlay(RoundedRectangle(cornerRadius: small ? 4 : 5.5, style: .continuous).strokeBorder(kind.ink.opacity(0.45), lineWidth: 0.75).padding(small ? 2.25 : 3))
        .rotationEffect(.degrees(-4))
        .shadow(color: Theme.shadow.opacity(0.15), radius: 2, y: 1)
        .frame(maxWidth: small ? 130 : 200, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: kind.name))
    }
}

/// The games to pick from, as chips in a row that scrolls sideways: the game's sign and
/// its name; the one picked is filled in.
struct GameChips<Value: Hashable>: View {
    let options: [(value: Value, title: String, symbol: String, slug: String)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.value) { option in
                    let on = option.value == selection
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { selection = option.value }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: option.symbol)
                                .font(.system(size: 13, weight: .semibold))
                            Text(verbatim: option.title)
                                .font(.system(size: 15, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(on ? Theme.onStrong : Theme.soft)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(on ? Theme.strong : Theme.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Theme.strong : Theme.line, lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: option.title))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("pick.\(option.slug)")
                }
            }
            .padding(.horizontal, 20)
        }
        // The row runs to the screen's edges, past the form's margins.
        .padding(.horizontal, -20)
    }
}
