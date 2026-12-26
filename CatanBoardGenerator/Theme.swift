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
    /// The printed outline of a card, and of a block of wood.
    static let cardLine = Color(light: 0x3A2015, dark: 0x7E664E)
    static let blockLine = Color(light: 0x3A2015, dark: 0x120B07)
    static let cardShadow = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0, alpha: 0.45) : UIColor(red: 0.23, green: 0.125, blue: 0.08, alpha: 0.24) })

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
    /// The moon behind the owl of the app's icon: for winners, under or beside dark things.
    /// On paper it is too pale to read; `crown` is its darker twin there.
    static let moon = Color(hex: 0xEAB243)

    // Roles
    static let accent = Color(light: 0xAA502F, dark: 0xD26B42)
    static let onAccent = Color(hex: 0xFFF6E8)
    /// The side of a pressed-in accent button.
    static let accentDeep = Color(light: 0x7E3A20, dark: 0x87401F)
    static let crown = Color(light: 0xC8901E, dark: 0xEAB243)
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
        /// Readable on every paper of the app: at least 4.5 to 1.
        static let muted = UIColor.paper(light: 0x725F50, dark: 0xA89786)
    }
}

extension Font {
    /// The serif used for titles, like the lettering on a game box.
    /// At this size whatever the phone's text size: for words that are part of a picture.
    /// Everything else uses `type` and `display` on the view.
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
    let symbol: PrintIcon.Name
}

extension Terrain {
    var info: TerrainInfo {
        switch self {
        case .forest:
            return TerrainInfo(name: String(localized: "Forest"), resource: String(localized: "Lumber"), face: Theme.forest, ink: Color(hex: 0xF3F5EA), symbol: .pine)
        case .hills:
            return TerrainInfo(name: String(localized: "Hills"), resource: String(localized: "Brick"), face: Theme.brick, ink: Color(hex: 0xFFEFE6), symbol: .bricks)
        case .pasture:
            return TerrainInfo(name: String(localized: "Pasture"), resource: String(localized: "Wool"), face: Theme.grass, ink: Color(hex: 0xF0FAEC), symbol: .sheep)
        case .fields:
            return TerrainInfo(name: String(localized: "Fields"), resource: String(localized: "Grain"), face: Theme.wheat, ink: Color(hex: 0x4A3606), symbol: .wheat)
        case .mountains:
            return TerrainInfo(name: String(localized: "Mountains"), resource: String(localized: "Ore"), face: Theme.stone, ink: Color(hex: 0xF2F5F9), symbol: .peaks)
        case .desert:
            return TerrainInfo(name: String(localized: "Desert"), resource: String(localized: "No number token"), face: Theme.cream, ink: Color(hex: 0x5A4A26), symbol: .desert)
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

extension View {
    /// The small heading above a group ("Game", "Distribution").
    func sectionLabel() -> some View {
        self.type(12, .bold)
            .kerning(1.2)
            .textCase(.uppercase)
            .foregroundStyle(Theme.muted)
    }
}

/// The crown that marks a winner.
struct Crown: View {
    var size: CGFloat = 16
    var color: Color = Theme.crown

    var body: some View {
        PrintIcon(.crown, size: size * 1.1)
            .foregroundStyle(color)
    }
}

// MARK: - Text size

extension View {
    /// Words at this size, larger or smaller with the phone's text size.
    func type(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(ScaledType(size: size, weight: weight, design: .default))
    }

    /// The same for titles, names and numbers, in the app's serif.
    func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> some View {
        modifier(ScaledType(size: size, weight: weight, design: .serif))
    }
}

private struct ScaledType: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.font(.system(size: scaled, weight: weight, design: design))
    }

    /// Large words grow less than small ones, as the system's own do.
    private var scaled: CGFloat {
        let style: UIFont.TextStyle = size >= 28 ? .largeTitle : size >= 20 ? .title2 : size >= 14 ? .body : .footnote
        return UIFontMetrics(forTextStyle: style)
            .scaledValue(for: size, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize)))
    }
}

extension View {
    /// The words on a button, and others with little room: on one line, or on two once they are very large.
    func buttonWords(_ alignment: TextAlignment = .center) -> some View { modifier(ButtonWords(alignment: alignment)) }

    /// A limit for words that share their place with a picture.
    func onPicture() -> some View { dynamicTypeSize(...DynamicTypeSize.xxLarge) }

    /// The same for the title of a sheet, between the buttons at its top.
    func sheetTitle() -> some View {
        display(18)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 74)
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct ButtonWords: ViewModifier {
    let alignment: TextAlignment
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(typeSize > .xLarge ? 0.6 : 0.8)
            .multilineTextAlignment(alignment)
    }
}

/// Side by side, or one under the other once the words are too large for that.
struct Pair<Content: View>: View {
    var spacing: CGFloat = 10
    var alignment: HorizontalAlignment = .center
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: alignment, spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
            // Equally high side by side.
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension Array where Element == GridItem {
    /// Faces with their names under them: four in a row, or two once the names are very large.
    static func faces(_ typeSize: DynamicTypeSize) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 2 : 4)
    }
}
