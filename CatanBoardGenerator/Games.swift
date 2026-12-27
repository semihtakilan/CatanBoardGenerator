import SwiftUI
import BoardCore

/// The game a memory is about. The names say which game a tool or a memory is for;
/// the app is not made by, or tied to, the makers of these games.
enum GameKind: Hashable {
    case catan
    case flip7
    case harmonies
    case okey
    case okey101
    case cascadia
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
        } else if stored == Yazboz.Kind.okey.rawValue {
            self = .okey
        } else if stored == Yazboz.Kind.okey101.rawValue {
            self = .okey101
        } else if stored == Cascadia.id {
            self = .cascadia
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
        case .cascadia: return Cascadia.id
        case .okey: return Yazboz.Kind.okey.rawValue
        case .okey101: return Yazboz.Kind.okey101.rawValue
        case .other(let name): return GameKind.otherPrefix + name
        }
    }

    var name: String {
        switch self {
        case .catan: return "Catan"
        case .flip7: return "Flip 7"
        case .harmonies: return "Harmonies"
        case .okey: return "Okey"
        case .okey101: return String(localized: "101 Okey")
        case .cascadia: return "Cascadia"
        case .other(let name): return name.isEmpty ? String(localized: "Another game") : name
        }
    }

    /// The name in capitals, as a stamp prints it. A game's own name keeps its letters
    /// whatever the phone's language; a name the group typed follows the language.
    var capitals: String {
        switch self {
        case .catan, .flip7, .harmonies, .okey, .okey101, .cascadia: return name.uppercased(with: Locale(identifier: "en"))
        case .other: return name.uppercased(with: .current)
        }
    }

    var symbol: PrintIcon.Name {
        switch self {
        case .catan: return .hexagon
        case .flip7: return .sheet
        case .harmonies: return .pine
        case .okey, .okey101: return .grid
        case .cascadia: return .peaks
        case .other: return .dice
        }
    }

    /// The game's emblem in the asset catalog, for the games that have one drawn. The
    /// masters are kept in `Design/Emblems`.
    var emblem: String? {
        switch self {
        case .catan: return "CatanEmblem"
        case .flip7: return "Flip7Emblem"
        case .harmonies: return "HarmoniesEmblem"
        case .okey, .okey101: return "OkeyEmblem"
        case .cascadia: return "CascadiaEmblem"
        case .other: return nil
        }
    }

    /// The emblem cut for one ink: it takes the colour it is printed in.
    var mark: String? {
        switch self {
        case .catan: return "CatanMark"
        case .flip7: return "Flip7Mark"
        case .harmonies: return "HarmoniesMark"
        case .okey, .okey101: return "OkeyMark"
        case .cascadia: return "CascadiaMark"
        case .other: return nil
        }
    }

    /// The game's small sign: its own emblem, small, where it has one.
    var sign: GameSign { emblem.map(GameSign.drawn) ?? .symbol(symbol) }

    /// The sign a stamp prints: the emblem cut for one ink where the game has one, as a
    /// stamp has a single colour.
    var stampSign: GameSign { mark.map(GameSign.inked) ?? sign }

    /// The stamp's ink.
    var ink: Color {
        switch self {
        case .catan: return Theme.accent
        case .flip7: return Color(light: 0x1F5E8C, dark: 0x7DB9E6)
        case .harmonies: return Color(light: 0x7A4E9C, dark: 0xC3A0E0)
        case .okey: return Color(light: 0x1E6B5C, dark: 0x7CCBB6)
        case .okey101: return Color(light: 0xA03050, dark: 0xF09AAE)
        case .cascadia: return Color(light: 0x4E6420, dark: 0xB5CC7A)
        case .other: return Theme.good
        }
    }

    /// Whether more than one player can win it: partners, or players level to the end.
    var sharesWins: Bool { self == .okey || self == .okey101 || self == .cascadia }

    /// Whether its rounds are called hands.
    var playsHands: Bool { self == .okey || self == .okey101 }

    /// Short and plain, for test hooks.
    var slug: String {
        switch self {
        case .catan: return "catan"
        case .flip7: return "flip7"
        case .harmonies: return "harmonies"
        case .okey: return "okey"
        case .okey101: return "okey101"
        case .cascadia: return "cascadia"
        case .other: return "other"
        }
    }

    /// The games with a tool of their own.
    static let own: Set<GameKind> = [.catan, .flip7, .harmonies, .okey, .okey101, .cascadia]

    /// The games with a tool of their own first, then the others by name.
    static func inOrder(_ kinds: Set<GameKind>) -> [GameKind] {
        kinds.sorted { a, b in
            func rank(_ kind: GameKind) -> Int {
                switch kind {
                case .catan: return 0
                case .flip7: return 1
                case .harmonies: return 2
                case .okey: return 3
                case .okey101: return 4
                case .cascadia: return 5
                case .other: return 6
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
            GameSignView(sign: kind.stampSign, size: small ? 9 : 11)
            Text(verbatim: kind.capitals)
                .type(small ? 10 : 12, .heavy)
                .kerning(small ? 0.9 : 1.3)
                .lineLimit(1)
        }
        .onPicture()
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

/// A small sign beside a game's name: the game's emblem in its own colours, the same
/// emblem cut for one ink, or one of the app's signs. The last two take the colour around them.
enum GameSign: Hashable {
    case drawn(String)
    case inked(String)
    case symbol(PrintIcon.Name)
}

struct GameSignView: View {
    let sign: GameSign
    /// The size of the words beside it. An emblem is shown larger: it is a
    /// whole picture and needs the room to be read.
    let size: CGFloat

    var body: some View {
        switch sign {
        case .drawn(let name):
            Image(name)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 1.7, height: size * 1.7)
        case .inked(let name):
            Image(name)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 1.8, height: size * 1.8)
        case .symbol(let name):
            PrintIcon(name, size: size * 1.35)
        }
    }
}

/// The games to pick from, as chips in a row that scrolls sideways: the game's sign and
/// its name; the one picked is filled in.
struct GameChips<Value: Hashable>: View {
    let options: [(value: Value, title: String, sign: GameSign, slug: String)]
    @Binding var selection: Value

    var body: some View {
        // All of them at a glance, set closer where that is what it takes; more games than fit
        // are scrolled through.
        ViewThatFits(in: .horizontal) {
            row(close: false)
            row(close: true)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    row(close: false).padding(.horizontal, 20)
                }
                // The one picked is in sight from the start.
                .onAppear { proxy.scrollTo(selection, anchor: .center) }
            }
            // This row runs to the screen's edges, past the form's margins.
            .padding(.horizontal, -20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(close: Bool) -> some View {
            HStack(spacing: close ? 5 : 8) {
                ForEach(options, id: \.value) { option in
                    let on = option.value == selection
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { selection = option.value }
                    } label: {
                        HStack(spacing: close ? 4 : 7) {
                            // "All" is said by its word alone.
                            if !close || option.slug != "all" { GameSignView(sign: option.sign, size: close ? 11.5 : 13) }
                            Text(verbatim: option.title)
                                .type(close ? 14 : 15, .semibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(on ? Theme.onStrong : Theme.soft)
                        .padding(.horizontal, close ? 7 : 14)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(PrintPlate(face: on ? Theme.strong : Theme.card, side: on ? nil : Theme.edge, depth: on ? 0 : 3, radius: 13, line: 1.7,
                                               ink: Theme.cardLine, seed: 81 + option.slug.count))
                        .offset(y: on ? 3 : 0)
                        .padding(.bottom, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: option.title))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("pick.\(option.slug)")
                }
            }
            .fixedSize(horizontal: true, vertical: false)
    }
}
