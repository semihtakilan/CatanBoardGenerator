import SwiftUI
import BoardCore

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    /// A colour with one value for the light appearance and one for the dark.
    static func paper(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// A colour that follows the phone's appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: .paper(light: light, dark: dark))
    }
}

/// The app's colours. They come from the printed set itself: the chocolate of its frames,
/// the cream of its tokens, the brick red of its hills and the navy of its sea.
///
/// The app follows the phone's appearance. In the light it is cream paper with dark ink;
/// in the dark, a walnut table with cream ink. The colours under "Paper", "Ink" and
/// "Roles" have a value for each. The set's own colours are the same in both: the board
/// and its pieces are objects, and look the same whatever the room's light.
enum Theme {
    // Paper
    static let bg = Color(uiColor: UI.bg)
    static let card = Color(uiColor: UI.card)
    static let line = Color(uiColor: UI.line)
    static let selected = Color(light: 0xFBEEDB, dark: 0x3D2B1E)
    static let well = Color(light: 0xEADFCB, dark: 0x362A21)
    /// The edge of a button, a dashed outline, a mark that is switched off.
    static let edge = Color(light: 0xCDBB9E, dark: 0x5C4A3B)

    // Ink
    static let text = Color(uiColor: UI.text)
    static let soft = Color(light: 0x5E4C3F, dark: 0xD0C1AF)
    static let muted = Color(uiColor: UI.muted)
    /// The strongest ink, for a chosen pill and the words on a pale button: chocolate on
    /// paper, cream on the dark table.
    static let strong = Color(light: 0x4D3324, dark: 0xE8DBB7)
    static let onStrong = Color(light: 0xFFF6E8, dark: 0x2B1D14)
    /// Dark ink for things that are pale in both appearances (a token, a wheat disc).
    static let ink = Color(hex: 0x2B1D14)

    // The set's filaments
    static let chocolate = Color(hex: 0x4D3324)
    static let cream = Color(hex: 0xE8DBB7)
    static let brick = Color(hex: 0xB15533)
    static let forest = Color(hex: 0x68724D)
    static let grass = Color(hex: 0x3F8E43)
    static let wheat = Color(hex: 0xE4BD68)
    static let navy = Color(hex: 0x042F56)
    static let stone = Color(light: 0x545454, dark: 0x7A7A7A)
    static let red = Color(hex: 0xDE4343)

    // Roles
    static let accent = Color(light: 0xB15533, dark: 0xD26B42)
    static let onAccent = Color(hex: 0xFFF6E8)
    /// The side of a pressed-in accent button.
    static let accentDeep = Color(light: 0x7E3A20, dark: 0x87401F)
    static let crown = Color(light: 0xC8901E, dark: 0xE0A93A)
    static let good = Color(light: 0x4E7A35, dark: 0x93C36E)
    static let warn = Color(light: 0xB4432C, dark: 0xEC7B62)
    static let switchOn = Color(hex: 0x5B7B3A)
    static let highlight = Color(hex: 0xFFC83D)
    /// What shadows are made of: chocolate on paper, black on the dark table.
    static let shadow = Color(light: 0x4D3324, dark: 0x000000)

    // The tables the two looks sit on
    static let deepSea = Color(hex: 0x03223F)
    static let classicSea = Color(hex: 0x2F80C2)
    static let classicSand = Color(hex: 0xE9D7A8)

    /// The colours the system's bars need, as UIKit colours.
    enum UI {
        static let bg = UIColor.paper(light: 0xF4EDE0, dark: 0x1B1511)
        static let card = UIColor.paper(light: 0xFFFBF3, dark: 0x29201A)
        static let line = UIColor.paper(light: 0xE2D5BF, dark: 0x46382D)
        static let text = UIColor.paper(light: 0x2B1D14, dark: 0xF3EADB)
        static let muted = UIColor.paper(light: 0x8A7766, dark: 0xA89786)
    }
}

extension Font {
    /// The serif used for titles, like the lettering on a game box.
    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension UIFont {
    static func display(_ size: CGFloat, weight: UIFont.Weight = .bold) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
    }
}

/// How a terrain is named and coloured.
struct TerrainInfo {
    let name: String
    let resource: String
    /// The terrain's colour in the printed set.
    let face: Color
    let ink: Color
    let symbol: String
}

extension Terrain {
    var info: TerrainInfo {
        switch self {
        case .forest:
            return TerrainInfo(name: String(localized: "Forest"), resource: String(localized: "Lumber"), face: Theme.forest, ink: Color(hex: 0xF3F5EA), symbol: "tree.fill")
        case .hills:
            return TerrainInfo(name: String(localized: "Hills"), resource: String(localized: "Brick"), face: Theme.brick, ink: Color(hex: 0xFFEFE6), symbol: "rectangle.split.2x2.fill")
        case .pasture:
            return TerrainInfo(name: String(localized: "Pasture"), resource: String(localized: "Wool"), face: Theme.grass, ink: Color(hex: 0xF0FAEC), symbol: "cloud.fill")
        case .fields:
            return TerrainInfo(name: String(localized: "Fields"), resource: String(localized: "Grain"), face: Theme.wheat, ink: Color(hex: 0x4A3606), symbol: "laurel.leading")
        case .mountains:
            return TerrainInfo(name: String(localized: "Mountains"), resource: String(localized: "Ore"), face: Theme.stone, ink: Color(hex: 0xF2F5F9), symbol: "mountain.2.fill")
        case .desert:
            return TerrainInfo(name: String(localized: "Desert"), resource: String(localized: "No number token"), face: Theme.cream, ink: Color(hex: 0x5A4A26), symbol: "sun.max.fill")
        }
    }
}

extension PortType {
    /// "3:1" for the open port, "2:1" for a resource port.
    var rate: String { self == .any ? "3:1" : "2:1" }
    /// "Wool port"
    var name: String { terrain.map { String(localized: "\($0.info.resource) port") } ?? String(localized: "3:1 port") }
}

extension IslandConfig {
    var packName: String { pack == .base ? String(localized: "Base") : String(localized: "5–6 players") }
    var modeName: String { mode == .balanced ? String(localized: "Balanced") : String(localized: "Random") }
    /// "Base · Balanced"
    var label: String { "\(packName) · \(modeName)" }
}

extension Date {
    /// "December 12, 2026", or "12 Aralık 2026" in Turkish
    var longDay: String { formatted(.dateTime.day().month(.wide).year()) }
    /// "December 12", or "12 Aralık" in Turkish
    var shortDay: String { formatted(.dateTime.day().month(.wide)) }
}

// MARK: Shared styles

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Theme.onAccent)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background(Theme.accentDeep, in: RoundedRectangle(cornerRadius: 16, style: .continuous).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 3 : 0)
            .opacity(enabled ? 1 : 0.4)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.strong)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1.5))
            .background(Theme.edge, in: RoundedRectangle(cornerRadius: 16, style: .continuous).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 3 : 0)
    }
}

extension View {
    /// The small heading above a group ("Game", "Distribution").
    func sectionLabel() -> some View {
        self.font(.system(size: 12, weight: .bold))
            .kerning(1.2)
            .textCase(.uppercase)
            .foregroundStyle(Theme.muted)
    }

    /// The standard paper card.
    func card(radius: CGFloat = 16) -> some View {
        self.background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            .shadow(color: Theme.shadow.opacity(0.07), radius: 8, y: 3)
    }
}

/// The crown that marks a winner.
struct Crown: View {
    var size: CGFloat = 16
    var color: Color = Theme.crown

    var body: some View {
        Image(systemName: "crown.fill")
            .font(.system(size: size * 0.8))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

/// Two choices side by side: a warmer stand-in for the system's segmented control.
struct ChoicePills<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(size: compact ? 14 : 15, weight: .semibold))
                        .foregroundStyle(on ? Theme.onStrong : Theme.soft)
                        .frame(maxWidth: .infinity, minHeight: compact ? 34 : 40)
                        .background(on ? Theme.strong : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
