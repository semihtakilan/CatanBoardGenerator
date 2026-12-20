import SwiftUI
import BoardCore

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
}

/// The app's colours. They come from the printed set itself: the chocolate of its frames,
/// the cream of its tokens, the brick red of its hills and the navy of its sea.
enum Theme {
    // Paper
    static let bg = Color(hex: 0xF4EDE0)
    static let card = Color(hex: 0xFFFBF3)
    static let line = Color(hex: 0xE2D5BF)
    static let selected = Color(hex: 0xFBEEDB)
    static let well = Color(hex: 0xEADFCB)

    // Ink
    static let text = Color(hex: 0x2B1D14)
    static let soft = Color(hex: 0x5E4C3F)
    static let muted = Color(hex: 0x8A7766)

    // The set's filaments
    static let chocolate = Color(hex: 0x4D3324)
    static let cream = Color(hex: 0xE8DBB7)
    static let brick = Color(hex: 0xB15533)
    static let forest = Color(hex: 0x68724D)
    static let grass = Color(hex: 0x3F8E43)
    static let wheat = Color(hex: 0xE4BD68)
    static let navy = Color(hex: 0x042F56)
    static let stone = Color(hex: 0x545454)
    static let red = Color(hex: 0xDE4343)

    // Roles
    static let accent = brick
    static let onAccent = Color(hex: 0xFFF6E8)
    static let crown = Color(hex: 0xC8901E)
    static let good = Color(hex: 0x4E7A35)
    static let warn = Color(hex: 0xB4432C)
    static let switchOn = Color(hex: 0x5B7B3A)
    static let highlight = Color(hex: 0xFFC83D)

    // The tables the two looks sit on
    static let deepSea = Color(hex: 0x03223F)
    static let classicSea = Color(hex: 0x2F80C2)
    static let classicSand = Color(hex: 0xE9D7A8)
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
            return TerrainInfo(name: "Orman", resource: "Odun", face: Theme.forest, ink: Color(hex: 0xF3F5EA), symbol: "tree.fill")
        case .hills:
            return TerrainInfo(name: "Tepe", resource: "Tuğla", face: Theme.brick, ink: Color(hex: 0xFFEFE6), symbol: "rectangle.split.2x2.fill")
        case .pasture:
            return TerrainInfo(name: "Mera", resource: "Yün", face: Theme.grass, ink: Color(hex: 0xF0FAEC), symbol: "cloud.fill")
        case .fields:
            return TerrainInfo(name: "Tarla", resource: "Buğday", face: Theme.wheat, ink: Color(hex: 0x4A3606), symbol: "laurel.leading")
        case .mountains:
            return TerrainInfo(name: "Dağ", resource: "Maden", face: Theme.stone, ink: Color(hex: 0xF2F5F9), symbol: "mountain.2.fill")
        case .desert:
            return TerrainInfo(name: "Çöl", resource: "Sayı pulu yok", face: Theme.cream, ink: Color(hex: 0x5A4A26), symbol: "sun.max.fill")
        }
    }
}

extension PortType {
    /// "3:1" for the open port, "2:1" for a resource port.
    var rate: String { self == .any ? "3:1" : "2:1" }
    var name: String { terrain.map { "\($0.info.resource) limanı" } ?? "3:1 liman" }
}

extension IslandConfig {
    var packName: String { pack == .base ? "Temel" : "5–6 oyuncu" }
    var modeName: String { mode == .balanced ? "Dengeli" : "Rastgele" }
    /// "Ada #7 · Temel · Dengeli"
    var label: String { "Ada #\(seed) · \(packName) · \(modeName)" }
    /// "Temel · Dengeli · Ada #7"
    var subtitle: String { "\(packName) · \(modeName) · Ada #\(seed)" }
}

extension Date {
    private static let turkish = Locale(identifier: "tr_TR")
    /// "12 Aralık 2026"
    var longTurkish: String { formatted(.dateTime.day().month(.wide).year().locale(Date.turkish)) }
    /// "12 Aralık"
    var shortTurkish: String { formatted(.dateTime.day().month(.wide).locale(Date.turkish)) }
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
            .background(Color(hex: 0x7E3A20), in: RoundedRectangle(cornerRadius: 16, style: .continuous).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 3 : 0)
            .opacity(enabled ? 1 : 0.4)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.chocolate)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: 0xCDBB9E), lineWidth: 1.5))
            .background(Color(hex: 0xCDBB9E), in: RoundedRectangle(cornerRadius: 16, style: .continuous).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 3 : 0)
    }
}

extension View {
    /// The small heading above a group ("Oyun", "Dağılım").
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
            .shadow(color: Theme.chocolate.opacity(0.07), radius: 8, y: 3)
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
                        .foregroundStyle(on ? Theme.onAccent : Theme.soft)
                        .frame(maxWidth: .infinity, minHeight: compact ? 34 : 40)
                        .background(on ? Theme.chocolate : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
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
