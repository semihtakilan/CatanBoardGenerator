import SwiftUI

/// The app's own world: a small land built from game pieces, under a night-paper sky. It is
/// printed in the same hand as the games' emblems. The masters are kept in `Design/World`.
///
/// Small things in it move, slowly: clouds drift, stars twinkle, the lantern breathes.
/// With Reduce Motion on, everything stands still.

// MARK: - Light and motion

/// The world's pictures were printed for daylight; on the dark table they are dimmed.
private struct Dusk: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let light: Double

    func body(content: Content) -> some View {
        content.colorMultiply(scheme == .dark ? Color(white: light) : .white)
    }
}

extension View {
    /// Dims a picture of the world when the phone is in its dark appearance.
    func dusk(_ light: Double = 0.68) -> some View { modifier(Dusk(light: light)) }

    /// Moves a part of the world to and fro, unless the phone asks for less motion.
    func sway<Moved: View>(every seconds: Double, @ViewBuilder _ moved: @escaping (AnyView, Double) -> Moved) -> some View {
        Sway(seconds: seconds, still: AnyView(geometryGroup()), moved: moved)
    }
}

/// The tests wait for the screen to come to rest, so they switch the motion off.
private let worldStandsStill = ProcessInfo.processInfo.environment["STILL_WORLD"] != nil

private struct Sway<Moved: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let seconds: Double
    let still: AnyView
    @ViewBuilder let moved: (AnyView, Double) -> Moved

    var body: some View {
        if reduceMotion || worldStandsStill {
            still
        } else {
            PhaseAnimator([0.0, 1.0]) { phase in
                moved(still, phase)
                    // Only this movement is slow: where the piece stands is settled at once.
                    .geometryGroup()
            } animation: { _ in
                .easeInOut(duration: seconds / 2)
            }
        }
    }
}

// MARK: - Sky

/// The sky at the top of a page: the moon, two clouds and a few stars, kept to the right of
/// the title and clear of the buttons.
struct WorldSky: View {
    /// Under a page with buttons in its bar: the stars that would lie on them stay away.
    var barred = false
    /// On a phone without a notch the title is higher, and the moon beside it.
    var high = false
    @Environment(\.colorScheme) private var scheme

    private static let stars: [(x: CGFloat, y: CGFloat, size: CGFloat, every: Double)] = [
        (0.07, 65, 10, 3.6), (0.46, 68, 8, 4.7), (0.60, 58, 12, 5.9),
        (0.87, 68, 8, 4.1), (0.64, 131, 8, 3.9),
    ]

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            // Before the screen has its size there is nothing to place, and nothing that
            // could be seen gliding to its place.
            if width > 0 { sky(width).offset(y: high ? -32 : 0) }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func sky(_ width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if scheme == .dark {
                RadialGradient(colors: [Color(hex: 0xF3C46A, opacity: 0.26), Color(hex: 0xF3C46A, opacity: 0)],
                               center: .center, startRadius: 0, endRadius: 74)
                    .frame(width: 148, height: 148)
                    .position(x: width * 0.73, y: 81)
            }
            ForEach(Self.stars.indices, id: \.self) { index in
                let star = Self.stars[index]
                if !(barred && (index == 0 || index == 3)) {
                Star()
                    .fill(scheme == .dark ? Color(hex: 0xF3D9A0) : Color(hex: 0x1F3F63))
                    .frame(width: star.size, height: star.size)
                    .opacity(0.85)
                    .sway(every: star.every) { still, phase in still.opacity(1 - 0.7 * phase) }
                    .position(x: width * star.x, y: star.y)
                }
            }
            piece("WorldMoon", width: 45, light: 0.88)
                .sway(every: 9) { still, phase in still.rotationEffect(.degrees(-4 * phase)).offset(y: 4 * phase) }
                .position(x: width * 0.73, y: 81)
            piece("WorldCloudSmall", width: 48, light: 0.88)
                .sway(every: 22) { still, phase in still.offset(x: 14 * phase) }
                .position(x: width * 0.585, y: 95)
            piece("WorldCloudBig", width: 82, light: 0.88)
                .sway(every: 27) { still, phase in still.offset(x: -16 * phase) }
                .position(x: width - 54, y: 119)
        }
    }

    private func piece(_ name: String, width: CGFloat, light: Double) -> some View {
        Image(name).resizable().scaledToFit().frame(width: width).dusk(light)
    }
}

/// A four-pointed star, as cut with a gouge.
private struct Star: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let outer = min(rect.width, rect.height) / 2, inner = outer * 0.28
        for point in 0..<8 {
            let angle = Double(point) * .pi / 4 - .pi / 2
            let radius = point.isMultiple(of: 2) ? outer : inner
            let spot = CGPoint(x: rect.midX + radius * cos(angle), y: rect.midY + radius * sin(angle))
            if point == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Land

/// The valley at the end of the road: four friends at a table, under a lantern that is lit
/// when the phone is dark.
struct WorldValley: View {
    @Environment(\.colorScheme) private var scheme

    static let aspect: CGFloat = 1184.0 / 768.0
    /// Where the drawn path comes over the hill, as a part of the picture.
    static let pathStart = UnitPoint(x: 0.355, y: 0.092)
    private static let lantern = UnitPoint(x: 0.625, y: 0.64)

    var body: some View {
        Image("WorldValley")
            .resizable()
            .interpolation(.high)
            .aspectRatio(Self.aspect, contentMode: .fit)
            .dusk()
            .overlay {
                if scheme == .dark {
                    GeometryReader { geo in
                        RadialGradient(colors: [Color(hex: 0xFFCD6E, opacity: 0.6), Color(hex: 0xFFBE5A, opacity: 0.18), Color(hex: 0xFFBE5A, opacity: 0)],
                                       center: .center, startRadius: 0, endRadius: 64)
                            .frame(width: 128, height: 128)
                            .sway(every: 4.5) { still, phase in still.opacity(1 - 0.35 * phase) }
                            .position(x: geo.size.width * Self.lantern.x, y: geo.size.height * Self.lantern.y)
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// The land the road runs through: whole scenes one below the other, each beginning behind
/// the last hill of the one before, for as long as the road goes on.
struct WorldScenes: View {
    let width: CGFloat
    /// Where the valley's skyline begins: the scenes run on behind it.
    let end: CGFloat
    /// The mountains stand up a little over the road's beginning.
    var start: CGFloat = -30
    /// A page may open on a scene of its own.
    var podium = false

    private struct Scene: Identifiable {
        let id: Int
        let picture: String
        let height: CGFloat
        let y: CGFloat
        let turned: Bool
    }

    /// Height, and how deep the skyline cuts into it, for a width of one.
    private static let drawn: [(picture: String, height: CGFloat, ridge: CGFloat)] = [
        ("WorldScene1", 1.96706, 0.22804), ("WorldScene2", 2.00760, 0.09375),
    ]

    private var scenes: [Scene] {
        var laid: [Scene] = [], y = start
        if podium {
            laid.append(Scene(id: 0, picture: "WorldPodium", height: Podium.aspect * width, y: y, turned: false))
            y += (Podium.aspect - Self.drawn[1].ridge) * width - 4
            if y > end { return laid }
        }
        while laid.count < 40 {
            let scene = Self.drawn[laid.count % 2]
            laid.append(Scene(id: laid.count, picture: scene.picture, height: scene.height * width, y: y, turned: (laid.count / 2).isMultiple(of: 2)))
            let bottom = y + scene.height * width
            if bottom > end + 52 { break }
            y = bottom - Self.drawn[laid.count % 2].ridge * width - 4
        }
        return laid
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(scenes) { scene in
                Image(scene.picture)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: width, height: scene.height)
                    .scaleEffect(x: scene.turned ? -1 : 1)
                    .dusk(0.6)
                    .offset(y: scene.y)
            }
        }
        .frame(width: width, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The village green where the players stand: three tree stumps under strings of lanterns, a
/// camp fire in the grass below. It says where on the picture everything is, for a width of one.
enum Podium {
    static let aspect: CGFloat = 1.93243

    struct Stump {
        /// The middle of its flat top, and where its bark begins below it.
        let top: CGPoint
        let bark: CGFloat
        let label: CGFloat
    }

    /// For the first, the second and the third.
    static let stumps = [
        Stump(top: CGPoint(x: 0.497, y: 0.385), bark: 0.482, label: 0.33),
        Stump(top: CGPoint(x: 0.172, y: 0.466), bark: 0.549, label: 0.27),
        Stump(top: CGPoint(x: 0.818, y: 0.566), bark: 0.653, label: 0.28),
    ]
    /// Where the grass begins.
    static let foot: CGFloat = 0.90

    /// The same stumps with equals standing equally high: the second beside the first, the
    /// third beside the second.
    static func stumps(secondUp: Bool, thirdUp: Bool) -> [Stump] {
        func raised(_ stump: Stump, _ by: CGFloat) -> Stump {
            Stump(top: CGPoint(x: stump.top.x, y: stump.top.y - by), bark: stump.bark - by, label: stump.label)
        }
        return [stumps[0], secondUp ? raised(stumps[1], 0.081) : stumps[1],
                thirdUp ? raised(stumps[2], secondUp ? 0.181 : 0.100) : stumps[2]]
    }
}

/// The lower stumps grown to the height of the one they are level with, drawn over the green.
struct PodiumLevels: View {
    let width: CGFloat
    let secondUp: Bool
    let thirdUp: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if secondUp { piece("WorldStumpSecondUp", CGRect(x: 0.02956, y: 0.29899, width: 0.27449, height: 0.33868)) }
            if thirdUp && secondUp { piece("WorldStumpThirdTop", CGRect(x: 0.63514, y: 0.29561, width: 0.35135, height: 0.39865)) }
            if thirdUp && !secondUp { piece("WorldStumpThirdUp", CGRect(x: 0.63514, y: 0.37669, width: 0.35051, height: 0.30828)) }
        }
        .frame(width: width, height: Podium.aspect * width, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func piece(_ name: String, _ box: CGRect) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .frame(width: box.width * width, height: box.height * width)
            .dusk(0.6)
            .offset(x: box.minX * width, y: box.minY * width)
    }
}

/// The lanterns and the camp fire of the green, lit when the phone is dark.
struct PodiumGlow: View {
    let width: CGFloat
    @Environment(\.colorScheme) private var scheme

    private static let lights: [(spot: CGPoint, size: CGFloat, every: Double)] = [
        (CGPoint(x: 0.19, y: 0.315), 0.42, 5.3), (CGPoint(x: 0.82, y: 0.325), 0.42, 6.1), (CGPoint(x: 0.503, y: 1.19), 0.66, 2.9),
    ]

    var body: some View {
        if scheme == .dark {
            ZStack(alignment: .topLeading) {
                ForEach(Self.lights.indices, id: \.self) { index in
                    let light = Self.lights[index], size = light.size * width
                    RadialGradient(colors: [Color(hex: 0xFFCD6E, opacity: 0.42), Color(hex: 0xFFBE5A, opacity: 0.14), Color(hex: 0xFFBE5A, opacity: 0)],
                                   center: .center, startRadius: 0, endRadius: size / 2)
                        .frame(width: size, height: size)
                        .sway(every: light.every) { still, phase in still.opacity(1 - 0.35 * phase) }
                        .position(x: light.spot.x * width, y: light.spot.y * width)
                }
            }
            .frame(width: width, height: Podium.aspect * width)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }
}

/// The open sea round the island: the horizon under the sky, the near shore at the screen's
/// foot, and as much calm water between them as the phone is tall.
struct IslandSea: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                water("WorldSeaFar", aspect: 1184.0 / 897.0, geo.size.width)
                    .frame(maxHeight: .infinity, alignment: .top)
                water("WorldSeaShore", aspect: 1184.0 / 1550.0, geo.size.width)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func water(_ name: String, aspect: CGFloat, _ width: CGFloat) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .frame(width: width, height: width / aspect)
            .dusk(0.6)
    }
}

/// The same sea in little, for the foot of a page: the horizon above, and the shore close below.
private struct IslandBay: View {
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack {
                water("WorldSeaFar", height: width * 897 / 1184)
                    .frame(maxHeight: .infinity, alignment: .top)
                water("WorldSeaShore", height: width * 1550 / 1184)
                    // Only the land and the water at its feet; the open water runs over into the horizon's.
                    .mask(alignment: .bottom) {
                        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18)], startPoint: .top, endPoint: .bottom)
                            .frame(height: width * 0.8)
                    }
                    .frame(height: geo.size.height, alignment: .bottom)
            }
            .frame(width: width, height: geo.size.height)
            .clipped()
        }
    }

    private func water(_ name: String, height: CGFloat) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .frame(height: height)
            .dusk(0.6)
    }
}

/// Cuts a view off at its lower edge only.
struct FlatFoot: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY - 200, width: rect.width, height: rect.height + 200))
    }
}

/// The land of one game, for the foot of its own tool: Harmonies' river valley, Flip 7's
/// town of cards.
struct GameLand: View {
    let game: GameKind
    let picture: String
    let aspect: CGFloat

    static let harmonies = GameLand(game: .harmonies, picture: "WorldHarmonies", aspect: 1184.0 / 830.0)
    /// The bay the island lies off: drawn from the pictures of its sea.
    static let catan = GameLand(game: .catan, picture: "WorldSeaShore", aspect: 1184.0 / 1040.0)
    static let flip7 = GameLand(game: .flip7, picture: "WorldFlip7", aspect: 1184.0 / 920.0)
    static let cascadia = GameLand(game: .cascadia, picture: "WorldCascadia", aspect: 1184.0 / 830.0)
    static let okeyAspect: CGFloat = 1184.0 / 830.0

    var body: some View {
        Group {
            if game == .catan {
                Color.clear
                    .aspectRatio(aspect, contentMode: .fit)
                    .overlay { IslandBay() }
            } else {
                Image(picture)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(aspect, contentMode: .fit)
                    .dusk()
            }
        }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

// MARK: - Awake

extension View {
    /// Keeps the phone from locking itself while this is true: the cards are in the hands,
    /// not the phone.
    func staysAwake(_ on: Bool = true) -> some View { modifier(Awake(on: on)) }
}

private struct Awake: ViewModifier {
    let on: Bool
    @State private var held = false

    /// How many pages ask for it now: one may open before the other has gone.
    @MainActor private static var asking = 0

    func body(content: Content) -> some View {
        content
            .onAppear { hold(on) }
            .onChange(of: on) { _, on in hold(on) }
            .onDisappear { hold(false) }
    }

    private func hold(_ wanted: Bool) {
        guard wanted != held else { return }
        held = wanted
        Awake.asking += wanted ? 1 : -1
        UIApplication.shared.isIdleTimerDisabled = Awake.asking > 0
    }
}

// MARK: - Page

/// A page that lies in the drawn world, from the moon beside its title down to the last
/// blade of grass. All of it moves as one picture, and it stops where it ends instead of
/// stretching like rubber. The title is part of the page for that reason: the system's own
/// large title changes the page's height while it shrinks, and needs the rubber to come back.
struct WorldPage<Content: View>: View {
    let title: Text
    /// There are buttons in the bar: the stars that would lie on them stay away.
    var barred = true
    /// There is a way back in the bar, where the title would run through its words: it fades
    /// before it gets there.
    var backed = false
    /// Gets the width, and the height between the title and the page's foot.
    @ViewBuilder let content: (CGSize) -> Content
    /// The title has gone under the bar, which then shows it.
    @State private var passed = false

    private let line: CGFloat = 52

    var body: some View {
        GeometryReader { screen in
            let bar = screen.safeAreaInsets.top
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    title
                        .display(38)
                        .onPicture()
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 16)
                        .offset(y: -5)
                        .frame(height: line, alignment: .topLeading)
                        .visualEffect { [backed] words, place in
                            words.opacity(backed ? 1 - (bar - place.frame(in: .global).minY) / 16 : 1)
                        }
                        // The land's highest tops stand behind it.
                        .zIndex(1)
                    content(CGSize(width: screen.size.width, height: max(0, screen.size.height - line)))
                }
                .frame(width: screen.size.width, alignment: .leading)
                .background(alignment: .top) {
                    WorldSky(barred: barred, high: bar < 80)
                        .frame(width: screen.size.width, height: 160)
                        .offset(y: -bar)
                }
                .background { HoldStill(line: backed ? 20 : line - 12, passed: $passed) }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                title
                    .display(17, .semibold)
                    .foregroundStyle(Theme.text)
                    .opacity(passed ? 1 : 0)
                    .accessibilityHidden(true)
                    .animation(.easeOut(duration: 0.18), value: passed)
            }
        }
    }
}

/// The bar at the top of a page, with the app's own arrow back: paper, or clear where the
/// sky shows through it.
@MainActor enum BarLook {
    static let paper: UINavigationBarAppearance = {
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = Theme.UI.bg
        bar.shadowColor = .clear
        return dressed(bar)
    }()

    static let clear: UINavigationBarAppearance = {
        let bar = UINavigationBarAppearance()
        bar.configureWithTransparentBackground()
        return dressed(bar)
    }()

    private static func dressed(_ bar: UINavigationBarAppearance) -> UINavigationBarAppearance {
        bar.titleTextAttributes = [.font: UIFont.display(17, weight: .semibold), .foregroundColor: Theme.UI.text]
        let back = PrintIcon.Name.back.picture(17, before: 6)
        bar.setBackIndicatorImage(back, transitionMaskImage: back)
        return bar
    }
}

/// Finds the scroll view it lies in, takes the rubber out of it, which SwiftUI has no way to
/// ask for, and says when the page has moved up past a line.
private struct HoldStill: UIViewRepresentable {
    let line: CGFloat
    @Binding var passed: Bool

    func makeUIView(context: Context) -> Finder { Finder() }

    func updateUIView(_ view: Finder, context: Context) {
        view.moved = { up in
            let now = up > line
            // Not while the page is being laid out.
            if now != passed { DispatchQueue.main.async { passed = now } }
        }
        view.passed = passed
        view.hold()
    }

    final class Finder: UIView {
        var moved: ((CGFloat) -> Void)?
        var passed = false
        private weak var held: UIScrollView?
        private var watch: NSKeyValueObservation?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            hold()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            hold()
        }

        /// The bar turns to paper once the title has gone under it. Set on the page itself:
        /// SwiftUI's own way of doing it would bring the system's arrow back with it.
        private func dressBar() {
            var next: UIResponder? = self
            while let responder = next {
                if let page = responder as? UIViewController, page.parent is UINavigationController {
                    let look = passed ? BarLook.paper : BarLook.clear
                    if page.navigationItem.standardAppearance !== look {
                        page.navigationItem.standardAppearance = look
                        page.navigationItem.scrollEdgeAppearance = look
                        page.navigationItem.compactAppearance = look
                    }
                    return
                }
                next = responder.next
            }
        }

        func hold() {
            dressBar()
            var parent = superview
            while let view = parent {
                if let scroll = view as? UIScrollView {
                    if scroll.bounces { scroll.bounces = false }
                    if held !== scroll {
                        held = scroll
                        watch = scroll.observe(\.contentOffset, options: .initial) { [weak self] scroll, _ in
                            MainActor.assumeIsolated { self?.moved?(scroll.contentOffset.y + scroll.adjustedContentInset.top) }
                        }
                    }
                    return
                }
                parent = view.superview
            }
        }
    }
}

/// The near edge of the land, with a board for the small print and for what is about the app
/// itself: its version, its privacy policy, the way to write to whoever made it.
struct WorldSign: View {
    let text: LocalizedStringKey
    let width: CGFloat

    /// Where the privacy policy is published (the `docs` folder of the repository).
    static let privacyPolicy = URL(string: "https://semihtakilan.github.io/CatanBoardGenerator/privacy.html")!

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// The version goes along as the subject, so that it need not be asked for.
    private static var letter: URL {
        let subject = "Tablefolk \(version)".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: PartyReport.contact.absoluteString + "?subject=" + subject) ?? PartyReport.contact
    }

    var body: some View {
        Image("WorldSign")
            .resizable()
            .interpolation(.high)
            .frame(width: width, height: width * Self.aspect)
            .dusk()
            .overlay(alignment: .topLeading) {
                VStack(spacing: 0) {
                    Text(text)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                        .frame(maxHeight: .infinity)
                    HStack(spacing: 0) {
                        Text("Version \(Self.version)")
                            .padding(.trailing, 4)
                        link("Privacy", to: Self.privacyPolicy)
                        link("Write to us", to: Self.letter)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(height: 40)
                }
                    .type(12, .semibold)
                    .onPicture()
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 5)
                    .frame(width: Self.board.width * width, height: Self.board.height * width)
                    .offset(x: Self.board.minX * width, y: Self.board.minY * width)
            }
    }

    private func link(_ title: LocalizedStringKey, to url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .underline()
                // The same red on the board by day and by night.
                .foregroundStyle(Color(hex: 0x8F3A1E))
                .padding(.horizontal, 10)
                .frame(minWidth: 44, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
    }

    /// Of the picture, and of the free face of its board, for a width of one.
    static let aspect: CGFloat = 0.49493
    private static let board = CGRect(x: 0.1199, y: 0.1081, width: 0.7601, height: 0.2483)
    /// How far the grass reaches up over the land behind it.
    static let ridge: CGFloat = 0.0539
}

/// A page that ends in its game's land: the land lies at the foot of the screen, and below
/// the last line when the page is longer than that.
struct LandPage<Content: View>: View {
    let land: GameLand
    @ViewBuilder let content: Content

    var body: some View {
        WorldPage(title: Text(verbatim: land.game.name), backed: true) { room in
            VStack(spacing: 0) {
                content
                Spacer(minLength: 0)
                land
            }
            .frame(minHeight: room.height)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - Road

/// Flat stones laid one after another along a line.
struct SteppingStones: View {
    /// The stretches of road, each from one point to the next.
    let stretches: [Stretch]

    struct Stretch {
        var from: CGPoint
        var to: CGPoint
        /// How much of each end lies under a stop and stays empty.
        var clearStart: CGFloat = 0
        var clearEnd: CGFloat = 0
        /// The stones' width where the stretch ends; a road that runs away gets smaller.
        var endWidth: CGFloat = 30
    }

    private struct Stone: Identifiable {
        let id: Int
        let spot: CGPoint
        let width: CGFloat
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(stones) { stone in
                Image("WorldStone\(stone.id % 8 + 1)")
                    .resizable()
                    .scaledToFit()
                    .frame(width: stone.width)
                    .dusk()
                    .rotationEffect(.degrees([-7, 5, -3, 8, -5, 3][stone.id % 6]))
                    .position(stone.spot)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Walks each stretch and puts a stone down at every step.
    private var stones: [Stone] {
        var laid: [Stone] = []
        for stretch in stretches {
            let points = (0...80).map { point(on: stretch, at: CGFloat($0) / 80) }
            var lengths: [CGFloat] = [0]
            for index in 1..<points.count {
                lengths.append(lengths[index - 1] + hypot(points[index].x - points[index - 1].x, points[index].y - points[index - 1].y))
            }
            let start = stretch.clearStart, end = (lengths.last ?? 0) - stretch.clearEnd
            guard end > start else { continue }
            let steps = max(1, Int(((end - start) / 27).rounded()))
            for step in 0...steps {
                let share = CGFloat(step) / CGFloat(steps)
                let walked = start + (end - start) * share
                let index = lengths.firstIndex { $0 >= walked } ?? points.count - 1
                laid.append(Stone(id: laid.count, spot: points[index], width: 30 + (stretch.endWidth - 30) * share))
            }
        }
        return laid
    }

    /// The road leaves a stop downwards and bends over to the next one.
    private func point(on stretch: Stretch, at t: CGFloat) -> CGPoint {
        let a = stretch.from, d = stretch.to
        let dx = d.x - a.x, dy = d.y - a.y
        let b = CGPoint(x: a.x + dx * 0.24, y: a.y + dy * 0.56), c = CGPoint(x: a.x + dx * 0.76, y: a.y + dy * 0.44)
        let s = 1 - t
        return CGPoint(x: s*s*s*a.x + 3*s*s*t*b.x + 3*s*t*t*c.x + t*t*t*d.x,
                       y: s*s*s*a.y + 3*s*s*t*b.y + 3*s*t*t*c.y + t*t*t*d.y)
    }
}

// MARK: - Paper label

/// A label cut from paper: an inked edge and the hard shadow of a block print.
struct PaperLabel: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 15, bottomLeadingRadius: 19, bottomTrailingRadius: 14, topTrailingRadius: 20, style: .continuous)
        content
            .background(Theme.card, in: shape)
            .overlay(shape.strokeBorder(scheme == .dark ? Color(hex: 0x8A7055) : Theme.ink, lineWidth: 2))
            .background(shape.fill(scheme == .dark ? Color.black.opacity(0.45) : Theme.ink.opacity(0.88)).offset(x: 3, y: 4))
    }
}
