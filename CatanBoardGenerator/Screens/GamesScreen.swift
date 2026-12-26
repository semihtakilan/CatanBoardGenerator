import SwiftUI
import BoardCore

/// "Games": a road through the app's world, with a stop for every game. Each stop opens that
/// game's own tool: the island's map and setup, a score counter, a score sheet. The road ends
/// at the table where the friends are already sitting.
struct GamesScreen: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var counter: CounterStore
    @EnvironmentObject private var harmonies: HarmoniesStore
    @EnvironmentObject private var okey: OkeyStore
    @EnvironmentObject private var okey101: Okey101Store
    @EnvironmentObject private var cascadia: CascadiaStore

    /// The height of the question under the title.
    private static let question: CGFloat = 30

    var body: some View {
        WorldPage(title: Text("tab.games"), barred: false) { room in
            VStack(alignment: .leading, spacing: 0) {
                Text("What are you playing tonight?")
                    .type(15)
                    .onPicture()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Theme.soft)
                    .padding(.horizontal, 20)
                    .frame(height: Self.question, alignment: .top)
                    // The mountains stand up behind it.
                    .zIndex(1)
                GameRoad(stops: stops, width: room.width, room: room.height - Self.question)
                // The near edge of the land, over the foot of the valley.
                WorldSign(text: "Tablefolk is an unofficial companion, not made or endorsed by the games' makers. Game names belong to their owners.", width: room.width)
                    .padding(.top, -WorldSign.ridge * room.width)
            }
        }
    }

    private var stops: [GameStop] {
        [
            // A setup left half way is gone on with; otherwise the island is chosen first.
            GameStop(kind: .catan, tool: settingUp ? .board : .island, id: "game.island",
                     what: String(localized: "Map generator"),
                     about: String(localized: "A map generator: a fair island, laid out piece by piece."),
                     status: settingUp ? String(localized: "Setup in progress") : app.island?.label ?? "",
                     isOn: settingUp),
            GameStop(kind: .flip7, tool: .flip7, id: "game.flip7",
                     what: String(localized: "Score counter"),
                     about: String(localized: "A score counter: tap the cards each player turned up and the round adds itself up."),
                     status: roundOn ?? String(localized: "Up to \(Flip7.target) points"),
                     isOn: roundOn != nil),
            GameStop(kind: .harmonies, tool: .harmonies, id: "game.harmonies",
                     what: String(localized: "Score sheet"),
                     about: String(localized: "A score sheet: count what each board holds at the end and the sums are done."),
                     status: harmonies.game == nil ? String(localized: "End-of-game scoring") : String(localized: "Scoring in progress"),
                     isOn: harmonies.game != nil),
            GameStop(kind: .cascadia, tool: .cascadia, id: "game.cascadia",
                     what: String(localized: "Score sheet"),
                     about: String(localized: "A score sheet: count what each land holds at the end and the sums are done."),
                     status: cascadia.game == nil ? String(localized: "End-of-game scoring") : String(localized: "Scoring in progress"),
                     isOn: cascadia.game != nil),
            // Two games with the same tiles share a stop; the counter opens on the one played last.
            GameStop(kind: .okey, tool: .okey, id: "game.okey", name: String(localized: "Okey and 101"),
                     what: String(localized: "Score counter"),
                     about: String(localized: "A score counter: say who finished each hand and the points are written."),
                     status: handOn ?? String(localized: "Alone or in pairs"),
                     isOn: handOn != nil),
        ]
    }

    private var settingUp: Bool { app.island != nil && app.setupStep > 0 }

    /// The hand a game of Okey or 101 was left in.
    private var handOn: String? {
        let hands = [okey.game.flatMap { $0.isOver ? nil : $0.handNumber }, okey101.game.flatMap { $0.isOver ? nil : $0.handNumber }]
        return hands.compactMap { $0 }.first.map { String(localized: "Hand \($0) in progress") }
    }

    /// The round a game was left in, if one is still being counted.
    private var roundOn: String? {
        guard let game = counter.game, !game.isOver else { return nil }
        return String(localized: "Round \(game.roundNumber) in progress")
    }
}

/// One stop on the road.
private struct GameStop: Identifiable {
    let kind: GameKind
    let tool: GameTool
    let id: String
    /// On the label, where a stop is for more than one game.
    var name: String?
    /// What the tool is, in two words.
    let what: String
    /// What it does, for VoiceOver.
    let about: String
    let status: String
    /// A game was left in the middle: its label says so.
    var isOn = false
}

/// The road: the stops take turns left and right, stones lead from one to the next, through
/// the land and down to the valley. A new game is one more stop.
private struct GameRoad: View {
    let stops: [GameStop]
    let width: CGFloat
    /// The height left on the screen; the valley stands on its bottom edge.
    let room: CGFloat

    private let token: CGFloat = 124
    private var valley: CGFloat { width / WorldValley.aspect }
    /// How far the last stop reaches down over the valley's skyline.
    private let overlap: CGFloat = 46

    /// From one stop to the next: as the screen allows, but never cramped or lost.
    private var pace: CGFloat {
        guard stops.count > 1 else { return token }
        let free = room - valley + overlap - token
        return min(max(free / CGFloat(stops.count - 1), 122), 168)
    }

    private var stopsHeight: CGFloat { token + pace * CGFloat(stops.count - 1) }
    private var valleyTop: CGFloat { max(stopsHeight - overlap, room - valley) }

    private func centre(_ index: Int) -> CGPoint {
        let inset = 24 + token / 2
        return CGPoint(x: index.isMultiple(of: 2) ? inset : width - inset, y: token / 2 + pace * CGFloat(index))
    }

    private var stretches: [SteppingStones.Stretch] {
        stops.indices.dropLast().map {
            SteppingStones.Stretch(from: centre($0), to: centre($0 + 1), clearStart: token / 2 + 14, clearEnd: token / 2 + 14)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            WorldScenes(width: width, end: valleyTop)
                .frame(height: valleyTop + valley, alignment: .topLeading)
                .clipShape(FlatFoot())
            WorldValley()
                .frame(width: width, height: valley)
                .offset(y: valleyTop)
            SteppingStones(stretches: stretches)
            ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
                NavigationLink(value: stop.tool) {
                    StopView(stop: stop, token: token, tokenFirst: index.isMultiple(of: 2))
                        .frame(width: width, height: token)
                }
                .buttonStyle(StopStyle())
                .onPicture()
                .accessibilityIdentifier(stop.id)
                .offset(y: pace * CGFloat(index))
            }
        }
        .frame(width: width, height: valleyTop + valley, alignment: .topLeading)
    }
}

/// A stop: the game's emblem on a wooden token, and beside it a paper label with its name.
private struct StopView: View {
    let stop: GameStop
    let token: CGFloat
    let tokenFirst: Bool

    var body: some View {
        HStack(spacing: 12) {
            if tokenFirst { disc }
            label
            if !tokenFirst { disc }
        }
        .padding(tokenFirst ? .leading : .trailing, 24)
        .padding(tokenFirst ? .trailing : .leading, 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [stop.name ?? stop.kind.name, stop.about, stop.status].filter { !$0.isEmpty }.joined(separator: ". ")))
        .accessibilityAddTraits(.isButton)
    }

    private var disc: some View {
        Image("WorldToken")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .overlay {
                if let emblem = stop.kind.emblem {
                    Image(emblem)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(token * 0.11)
                        .offset(y: -token * 0.02)
                }
            }
            .dusk(0.86)
            .frame(width: token, height: token)
            .shadow(color: Color(hex: 0x1E1208, opacity: 0.45), radius: 6, y: 5)
    }

    private var label: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stop.name ?? stop.kind.name)
                    .display(21)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(verbatim: stop.isOn ? stop.status : stop.what)
                    .type(13.5, stop.isOn ? .semibold : .medium)
                    .foregroundStyle(stop.isOn ? Theme.accent : Theme.soft)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            PrintDisc(icon: .forward, size: 34)
        }
        .padding(.leading, 15)
        .padding(.trailing, 11)
        .padding(.vertical, 13)
        .modifier(PaperLabel())
        .rotationEffect(.degrees(tokenFirst ? -1 : 1))
    }
}

/// A stop gives a little under the finger, like a token pressed into the table.
private struct StopStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
