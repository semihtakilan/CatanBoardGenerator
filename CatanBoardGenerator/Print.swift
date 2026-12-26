import SwiftUI

/// The app's controls, in the hand of the games' emblems: blocks cut from wood and printed.
/// Every edge is a little uneven, every block has an inked outline and a side, and the ink
/// lets a few fibres of the paper through. The masters are in `Design/Icons`.

// MARK: - Icons

/// Small signs cut in the same hand; one ink, tinted by whoever uses them.
struct PrintIcon: View {
    enum Name: String {
        case plus = "IconPlus", minus = "IconMinus", check = "IconCheck", cross = "IconCross"
        case pencil = "IconPencil", crown = "IconCrown", paw = "IconPaw", cube = "IconCube"
        case people = "IconPeople", lock = "IconLock", dots = "IconDots", back = "IconBack"
        case undo = "IconUndo", sheet = "IconSheet", star = "IconStar", camera = "IconCamera"
        case dice = "IconDice", shuffle = "IconShuffle", sliders = "IconSliders", steps = "IconSteps"
        case photo = "IconPhoto", up = "IconUp", share = "IconShare", flame = "IconFlame"
        case eye = "IconEye", hidden = "IconHidden", talk = "IconTalk", me = "IconMe"
        case group = "IconGroup", bin = "IconBin", flag = "IconFlag", leave = "IconLeave"
        case pine = "IconPine", bricks = "IconBricks", sheep = "IconSheep", wheat = "IconWheat"
        case peaks = "IconPeaks", desert = "IconDesert", hexagon = "IconHexagon", fit = "IconFit"
        case sum = "IconSum", cloudAlert = "IconCloudAlert", talkAlert = "IconTalkAlert"
        case grid = "IconGrid", target = "IconTarget"
        /// The way back, turned round.
        case forward = "IconBack.turned"
    }

    let name: Name
    var size: CGFloat = 16

    init(_ name: Name, size: CGFloat = 16) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name == .forward ? Name.back.rawValue : name.rawValue)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .scaleEffect(x: name == .forward ? -1 : 1)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Words with one of the cut signs before them.
struct PrintLabel: View {
    let title: LocalizedStringKey
    let icon: PrintIcon.Name
    var size: CGFloat = 19

    init(_ title: LocalizedStringKey, icon: PrintIcon.Name, size: CGFloat = 19) {
        self.title = title
        self.icon = icon
        self.size = size
    }

    var body: some View {
        HStack(spacing: 8) {
            PrintIcon(icon, size: size)
            Text(title)
        }
    }
}

/// A line of a pop-up menu. The system draws those itself and shows a picture at the size it
/// has, so the sign goes in as a small picture of its own.
struct MenuLabel: View {
    let title: LocalizedStringKey
    let icon: PrintIcon.Name

    init(_ title: LocalizedStringKey, icon: PrintIcon.Name) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(uiImage: icon.picture(22))
        }
    }
}

extension PrintIcon.Name {
    /// The sign as a picture in one ink, for the places the system draws by itself.
    func picture(_ side: CGFloat, before: CGFloat = 0) -> UIImage {
        let size = CGSize(width: side + before, height: side)
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIImage(named: rawValue)?.withRenderingMode(.alwaysOriginal).draw(in: CGRect(x: before, y: 0, width: side, height: side))
        }
        .withRenderingMode(.alwaysTemplate)
    }
}

// MARK: - Shapes

/// A rounded rectangle cut by hand: straight little cuts, none quite on the line.
struct HandCut: InsettableShape {
    var radius: CGFloat = 16
    /// Which hand cut it: two shapes with the same seed and size are the same.
    var seed = 1
    var wobble: CGFloat = 0.55
    private var inset: CGFloat = 0

    init(radius: CGFloat = 16, seed: Int = 1, wobble: CGFloat = 0.55) {
        self.radius = radius
        self.seed = seed
        self.wobble = wobble
    }

    func inset(by amount: CGFloat) -> HandCut {
        var copy = self
        copy.inset += amount
        return copy
    }

    func path(in whole: CGRect) -> Path {
        let rect = whole.insetBy(dx: inset, dy: inset)
        guard rect.width > 1, rect.height > 1 else { return Path() }
        let r = min(max(radius - inset, 1), min(rect.width, rect.height) / 2)
        let across = rect.width - 2 * r, down = rect.height - 2 * r, arc = r * .pi / 2
        let sides = [across, arc, down, arc, across, arc, down, arc]
        let length = sides.reduce(0, +)
        // Long cuts along the sides, short ones round the corners, no two alike.
        var marks: [CGFloat] = [], walked: CGFloat = 0
        for (index, side) in sides.enumerated() {
            let cuts = max(1, Int((side / (index.isMultiple(of: 2) ? 17 : 4.5)).rounded()))
            for cut in 0..<cuts {
                let shift = cut == 0 ? 0 : 0.33 * HandCut.chance(seed + 7, marks.count)
                marks.append(walked + side * (CGFloat(cut) + shift) / CGFloat(cuts))
            }
            walked += side
        }
        var path = Path()
        for (cut, mark) in marks.enumerated() {
            var left = min(mark, length), side = 0
            while side < 7 && left > sides[side] { left -= sides[side]; side += 1 }
            var spot: CGPoint, out: CGVector
            if side.isMultiple(of: 2) {
                switch side {
                case 0: spot = CGPoint(x: rect.minX + r + left, y: rect.minY); out = CGVector(dx: 0, dy: -1)
                case 2: spot = CGPoint(x: rect.maxX, y: rect.minY + r + left); out = CGVector(dx: 1, dy: 0)
                case 4: spot = CGPoint(x: rect.maxX - r - left, y: rect.maxY); out = CGVector(dx: 0, dy: 1)
                default: spot = CGPoint(x: rect.minX, y: rect.maxY - r - left); out = CGVector(dx: -1, dy: 0)
                }
            } else {
                let centre = [CGPoint(x: rect.maxX - r, y: rect.minY + r), CGPoint(x: rect.maxX - r, y: rect.maxY - r),
                              CGPoint(x: rect.minX + r, y: rect.maxY - r), CGPoint(x: rect.minX + r, y: rect.minY + r)][side / 2]
                let angle = CGFloat(side / 2) * .pi / 2 - .pi / 2 + left / r
                out = CGVector(dx: cos(angle), dy: sin(angle))
                spot = CGPoint(x: centre.x + r * out.dx, y: centre.y + r * out.dy)
            }
            let off = wobble * HandCut.chance(seed, cut)
            spot.x += out.dx * off
            spot.y += out.dy * off
            if cut == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
        }
        path.closeSubpath()
        return path
    }

    /// A number from -1 to 1 that is always the same for the same cut.
    private static func chance(_ seed: Int, _ cut: Int) -> CGFloat {
        let wave = sin(Double(seed) * 78.233 + Double(cut) * 12.9898) * 43758.5453
        return CGFloat((wave - wave.rounded(.down)) * 2 - 1)
    }
}

/// The pale lines a gouge leaves along a block's edge, as on the emblems' tokens.
private struct Gouges: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        func groove(_ a: CGPoint, _ b: CGPoint, _ thick: CGFloat) {
            let middle = CGPoint(x: a.x + (b.x - a.x) * 0.4, y: a.y + (b.y - a.y) * 0.4)
            let long = max(hypot(b.x - a.x, b.y - a.y), 1), nx = -(b.y - a.y) / long * thick, ny = (b.x - a.x) / long * thick
            path.move(to: a)
            path.addQuadCurve(to: b, control: CGPoint(x: middle.x + nx, y: middle.y + ny))
            path.addQuadCurve(to: a, control: CGPoint(x: middle.x - nx, y: middle.y - ny))
        }
        groove(CGPoint(x: 13, y: 6.6), CGPoint(x: w * 0.40, y: 5.4), 1.7)
        groove(CGPoint(x: w * 0.43, y: 5.8), CGPoint(x: w * 0.50, y: 5.5), 1.2)
        groove(CGPoint(x: 5.8, y: h * 0.30), CGPoint(x: 6.4, y: h * 0.62), 1.3)
        groove(CGPoint(x: w - 14, y: h - 6.8), CGPoint(x: w * 0.68, y: h - 5.6), 1.5)
        groove(CGPoint(x: w * 0.64, y: h - 5.8), CGPoint(x: w * 0.59, y: h - 5.6), 1.1)
        return path
    }
}

// MARK: - Plate

/// A printed block: an inked outline round a flat colour, and, if it can be pressed, its
/// side showing below.
struct PrintPlate: View {
    let face: Color
    var side: Color?
    /// How much of the side shows: nothing once the block is pressed down.
    var depth: CGFloat = 0
    var radius: CGFloat = 16
    var line: CGFloat = 2
    var ink = Theme.blockLine
    var gouged = false
    var seed = 1

    var body: some View {
        ZStack {
            if let side, depth > 0 {
                HandCut(radius: radius, seed: seed + 3).fill(ink).offset(y: depth)
                HandCut(radius: radius, seed: seed + 4).inset(by: line).fill(side).offset(y: depth)
            }
            HandCut(radius: radius, seed: seed).fill(ink)
            HandCut(radius: radius, seed: seed + 1).inset(by: line).fill(face)
            if gouged {
                Image("PrintGrain")
                    .resizable(resizingMode: .tile)
                    .foregroundStyle(Theme.onAccent.opacity(0.20))
                    .clipShape(HandCut(radius: radius, seed: seed + 1).inset(by: line))
                Gouges().fill(Theme.onAccent.opacity(0.72))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// A small round token with a sign on it: plus, minus, a tick.
struct PrintDisc: View {
    let icon: PrintIcon.Name
    var size: CGFloat = 40
    var face = Theme.accent
    var side = Theme.accentDeep
    var tint = Theme.onAccent
    var flat = false
    /// A painted token has the dark outline of a block, an unpainted one that of a card.
    private var ink: Color { face == Theme.accent ? Theme.blockLine : Theme.cardLine }

    var body: some View {
        PrintIcon(icon, size: size * 0.46)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(PrintPlate(face: face, side: side, depth: flat ? 0 : max(2, size * 0.08), radius: size / 2, line: size < 30 ? 1.6 : 2, ink: ink, seed: 5))
    }
}

/// A round token that gives under the finger.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Buttons

/// The one thing to do on a page: a block of brick-red wood.
struct PrimaryButtonStyle: ButtonStyle {
    /// On a picture nothing may show through, even while the button waits.
    var solid = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .type(17, .bold)
            .foregroundStyle(Theme.onAccent)
            .buttonWords()
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(PrintPlate(face: Theme.accent, side: Theme.accentDeep, depth: down ? 0 : 5, line: 2.4, gouged: true))
            .offset(y: down ? 5 : 0)
            .compositingGroup()
            .opacity(enabled ? 1 : 0.45)
            .background { if solid && !enabled { HandCut(seed: 1).fill(Theme.bg).padding(.bottom, -5) } }
            .contentShape(Rectangle())
    }
}

/// The other thing to do: the same block, unpainted.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .type(17, .semibold)
            .foregroundStyle(Theme.strong)
            .buttonWords()
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(PrintPlate(face: Theme.card, side: Theme.edge, depth: down ? 0 : 4, ink: Theme.cardLine, seed: 11))
            .offset(y: down ? 4 : 0)
            .contentShape(Rectangle())
    }
}

/// A small block for the top of a sheet and for a word among others.
struct SmallButtonStyle: ButtonStyle {
    var strong = false
    /// As wide as its place, or only as wide as its word.
    var wide = true

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .type(15, .bold)
            .foregroundStyle(strong ? Theme.onAccent : Theme.strong)
            .buttonWords()
            .padding(.horizontal, 14)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 42 : 34)
            .background(PrintPlate(face: strong ? Theme.accent : Theme.card, side: strong ? Theme.accentDeep : Theme.edge, depth: down ? 0 : 3,
                                   radius: 11, line: 1.8, ink: strong ? Theme.blockLine : Theme.cardLine, seed: strong ? 21 : 25))
            .offset(y: down ? 3 : 0)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

extension View {
    /// A score sheet with something new on it is not lost to a slip of the thumb: pulling
    /// it down does nothing, and "Cancel" asks first.
    func keepsWhatWasTapped(_ changed: Bool, by name: String, asks: Binding<Bool>, leave: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(changed)
            .alert("Leave without saving?", isPresented: asks) {
                Button("Leave", role: .destructive, action: leave)
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("What you tapped for \(name) will be gone.")
            }
    }
}

/// Deleting and throwing away: a word without a block, but as wide to hit as its row.
struct WarnButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(16, .semibold)
            .foregroundStyle(Theme.warn)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
    }
}

// MARK: - Choices

/// Two choices side by side: a groove in the wood, and the block that lies in it.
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
                        .type(compact ? 14 : 15, .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .foregroundStyle(on ? Theme.onStrong : Theme.soft)
                        .frame(maxWidth: .infinity, minHeight: compact ? 34 : 40)
                        .background {
                            if on { PrintPlate(face: Theme.strong, radius: 11, line: 1.6, seed: 31) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .background(PrintPlate(face: Theme.well, radius: 15, line: 1.6, ink: Theme.cardLine, seed: 35))
    }
}

/// A switch: a wooden knob in a groove. To VoiceOver it is the system's own switch.
struct PrintToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrintSwitch(configuration: configuration)
    }

    private struct PrintSwitch: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            HStack(spacing: 10) {
                configuration.label
                Spacer(minLength: 0)
                PrintPlate(face: configuration.isOn ? Theme.switchOn : Theme.well, radius: 15, line: 1.8, ink: Theme.cardLine, seed: 41)
                    .frame(width: 54, height: 30)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        PrintPlate(face: Color(hex: 0xFFF6E8), side: Theme.cream, depth: 2, radius: 12, line: 1.6, seed: 45)
                            .frame(width: 24, height: 24)
                            .offset(y: -1)
                            .padding(.horizontal, 3.5)
                    }
                    .opacity(enabled ? 1 : 0.45)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard enabled else { return }
                withAnimation(.snappy(duration: 0.18)) { configuration.isOn.toggle() }
            }
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
        }
    }
}

// MARK: - Measures

/// How far along something is: a groove in the wood, inked up to there.
struct PrintMeter: View {
    /// From nothing to one.
    let share: CGFloat
    var color = Theme.accent
    var height: CGFloat = 9

    var body: some View {
        GeometryReader { bar in
            ZStack(alignment: .leading) {
                HandCut(radius: height / 2, seed: 61, wobble: 0.4).fill(Theme.cardLine)
                HandCut(radius: height / 2, seed: 62, wobble: 0.3).inset(by: 1.4).fill(Theme.well)
                HandCut(radius: height / 2, seed: 62, wobble: 0.3).inset(by: 1.4).fill(color)
                    .mask(alignment: .leading) { Rectangle().frame(width: bar.size.width * min(1, max(0, share))) }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Cards

extension View {
    /// The standard paper card, printed: an inked edge and a thin hard shadow.
    func card(radius: CGFloat = 16, face: Color = Theme.card, ink: Color = Theme.cardLine, line: CGFloat = 1.6) -> some View {
        background {
            ZStack {
                HandCut(radius: radius, seed: 53).fill(Theme.cardShadow).offset(x: 1.5, y: 3.5)
                PrintPlate(face: face, radius: radius, line: line, ink: ink, seed: 51)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }

    /// A picture set into the page: cut by hand, with an inked edge.
    func inkFrame(radius: CGFloat = 16) -> some View {
        clipShape(HandCut(radius: radius, seed: 57))
            .overlay(HandCut(radius: radius, seed: 57).strokeBorder(Theme.cardLine, lineWidth: 1.8))
    }

    /// A place still empty: a dashed edge.
    func emptyPlace(radius: CGFloat = 16) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Theme.cardLine.opacity(0.55), style: StrokeStyle(lineWidth: 1.8, dash: [7, 5])))
    }
}
