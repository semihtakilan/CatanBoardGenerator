import SwiftUI
import BoardCore

/// The generated island: overview, the step-by-step setup, and the "ready" state that
/// leads on to adding a memory. Tonight's island is built from what was chosen on the page
/// before; its settings also open here, in a sheet. The balance score waits behind a small button, so the
/// island has the screen to itself.
struct BoardScreen: View {
    let route: Route

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    private enum Phase { case overview, setup, done }
    @State private var phase: Phase = .overview
    /// Setup progress when looking at a past island; tonight's island keeps its own in `AppState`.
    @State private var pastStep = 0
    @State private var showForm = false
    @State private var showScore = false
    @State private var showSettings = false
    @State private var askShuffle = false

    private var isPast: Bool {
        if case .pastBoard = route { return true }
        return false
    }

    private var config: IslandConfig? {
        switch route {
        case .liveBoard: return app.island
        case .pastBoard(let config, _): return config
        }
    }

    private var step: Int {
        get { isPast ? pastStep : app.setupStep }
        nonmutating set {
            if isPast { pastStep = newValue } else { app.setupStep = newValue }
        }
    }

    var body: some View {
        Group {
            if let config {
                content(IslandStore.shared.island(for: config))
            } else {
                // Not reached: this page opens once there is an island.
                ContentUnavailableView {
                    PrintIcon(.hexagon, size: 48)
                    Text("No island yet")
                }
            }
        }
        // The island lies in the open sea, under a strip of sky.
        .background {
            IslandSea()
                .padding(.top, 34)
                .ignoresSafeArea(edges: .bottom)
        }
        .background(Theme.bg.ignoresSafeArea())
        // Both hands are on the pieces while the island is laid out.
        .staysAwake(phase == .setup)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        // The tabs show with tonight's island at rest; the setup and a past island have the
        // screen to themselves.
        .toolbar(isPast || phase != .overview ? .hidden : .visible, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // Out of the setup first, then back to where the island was opened from.
                Button(action: back) {
                    PrintIcon(.back, size: 20)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(backLabel)
            }
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(title)
                        .display(17, .semibold)
                        .foregroundStyle(Theme.text)
                    if let config {
                        Text(config.label)
                            .type(12)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                // Tonight's island takes new settings here.
                if !isPast && phase == .overview {
                    Button {
                        showSettings = true
                    } label: {
                        PrintIcon(.sliders, size: 24)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Island settings")
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            if let config {
                IslandSettingsSheet(current: config, avoidClustersSetting: app.avoidClusters)
            }
        }
        .sheet(isPresented: $showForm) {
            MemoryFormView(offeredBoard: config, game: .catan, justPlayed: true) { _ in
                phase = .overview
                app.showMemories()
            }
        }
    }

    // MARK: Layout

    /// The setup runs through every tile, the numbered spiral, then ports.
    private func stage(_ step: Int, _ island: Island) -> SetupStage {
        let tiles = island.tiles.count
        guard step < tiles else { return step == tiles ? .tokens : .ports }
        return app.rowByRow ? .row(island.geometry.cells[step].row) : .tile(step)
    }

    /// Where each stop of the setup begins: every tile, or the first one of every row, then
    /// the tokens and the ports. The place is always kept as a tile, so the way of going
    /// through them can change half way.
    private func stops(_ island: Island) -> [Int] {
        let tiles = island.tiles.count, cells = island.geometry.cells
        let starts = app.rowByRow ? (0..<tiles).filter { $0 == 0 || cells[$0].row != cells[$0 - 1].row } : Array(0..<tiles)
        return starts + [tiles, tiles + 1]
    }

    private func content(_ island: Island) -> some View {
        let current = min(max(step, 0), island.tiles.count + 1)
        let stops = stops(island)
        let stop = stops.lastIndex { $0 <= current } ?? 0
        return VStack(spacing: 12) {
            if phase == .setup {
                ChoicePills(options: [(false, String(localized: "Tile by tile")), (true, String(localized: "Row by row"))], selection: $app.rowByRow, compact: true)
                    .frame(maxWidth: 230)
                    // It says how the tiles are laid; the tokens and the ports come all at once.
                    // Its place is kept, so that the island stays below the horizon.
                    .shown(current < island.tiles.count)
            }

            // The board runs from edge to edge of the screen, so the island is as large as it
            // can be; pinching or double-tapping it looks closer.
            ZoomableBoard(island: island, look: app.look, stage: phase == .setup ? stage(current, island) : nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, -16)
                .animation(.snappy(duration: 0.25), value: current)
                // The sea frame is a hexagon, so the corner below it is empty: the
                // balance button sits there and costs the island no room.
                .overlay(alignment: .bottomTrailing) {
                    if phase == .overview {
                        ScoreButton(island: island) { showScore = true }
                            .padding(.trailing, 16)
                    }
                }

                .overlay(alignment: .bottomLeading) {
                    if phase == .overview && !isPast && app.before != nil {
                        UndoButton { withAnimation(.snappy(duration: 0.2)) { app.bringBack() } }
                            .padding(.leading, 16)
                            .transition(.opacity)
                    }
                }

            switch phase {
            case .overview:
                HStack(spacing: 10) {
                    if !isPast {
                        Button {
                            // A setup under way is not thrown away by a slip of the thumb.
                            if current > 0 { askShuffle = true } else { app.shuffle() }
                        } label: {
                            PrintLabel("Shuffle", icon: .shuffle)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    Button {
                        step = current
                        app.forgetBefore()
                        phase = .setup
                    } label: {
                        PrintLabel(current > 0 ? "Continue" : "Set up step by step", icon: .steps)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            case .setup:
                StepPanel(island: island, step: current, stop: stop, stops: stops.count, stage: stage(current, island), look: app.look)
                HStack(spacing: 10) {
                    Button(stop == 0 ? "Cancel" : "Back") {
                        if stop == 0 { phase = .overview } else { step = stops[stop - 1] }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button(stop >= stops.count - 1 ? "Done" : "Next") {
                        if stop >= stops.count - 1 {
                            step = 0
                            phase = .done
                        } else {
                            step = stops[stop + 1]
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            case .done:
                DonePanel()
                HStack(spacing: 10) {
                    Button("Back to the board") { phase = .overview }
                        .buttonStyle(SecondaryButtonStyle())
                    Button {
                        showForm = true
                    } label: {
                        PrintLabel("Add a memory", icon: .crown)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background(alignment: .top) { sky }
        // The island keeps most of the screen, however large the words.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.selection, trigger: current)
        .sensoryFeedback(.impact, trigger: island.config.seed)
        .sheet(isPresented: $showScore) {
            ScoreSheet(island: island)
        }
        .startOver(isPresented: $askShuffle) { app.shuffle() }
        // The way back to the island before is offered for a moment only. VoiceOver takes its
        // time to get there, so then it stays.
        .task(id: app.before?.island) {
            guard !isPast, app.before != nil, !UIAccessibility.isVoiceOverRunning else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation { app.forgetBefore() } }
        }
        .onDisappear { if !isPast { app.forgetBefore() } }
    }

    /// The moon and a cloud over the horizon, either side of the island.
    private var sky: some View {
        HStack {
            Image("WorldMoon").resizable().scaledToFit().frame(width: 30)
            Spacer()
            Image("WorldCloudSmall").resizable().scaledToFit().frame(width: 48)
        }
        .padding(.horizontal, 18)
        .dusk(0.88)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    // MARK: Header

    private var title: String {
        switch phase {
        case .setup: return String(localized: "Step-by-step setup")
        case .done: return String(localized: "The island is ready")
        case .overview:
            if case .pastBoard(_, let date) = route { return String(localized: "Island of \(date.shortDay)") }
            return String(localized: "Tonight's island")
        }
    }

    private var backLabel: String {
        switch phase {
        case .setup: return String(localized: "Leave the setup")
        case .done: return String(localized: "Back to the board")
        case .overview: return isPast ? String(localized: "Back to the memory")
            : (app.tools.first == .island ? String(localized: "Back to the choices") : String(localized: "Back to the games"))
        }
    }

    /// Back leaves the setup first, and the screen only after that, so a slip of the
    /// thumb never throws away the place in the setup.
    private func back() {
        guard phase == .overview else {
            phase = .overview
            return
        }
        dismiss()
    }
}

// MARK: Panels

private extension Island {
    /// The colour and the word that go with the balance score.
    var verdict: (color: Color, word: String) {
        score >= 85 ? (Theme.good, String(localized: "Very balanced"))
            : (score >= 70 ? (Theme.crown, String(localized: "Balanced")) : (Theme.warn, String(localized: "Left to chance")))
    }
}

/// "Balance 92": the score at a glance. Tapping it opens the details.
private struct ScoreButton: View {
    let island: Island
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text("Balance").sectionLabel()
                Text(verbatim: "\(island.score)")
                    .display(19)
                    .foregroundStyle(island.verdict.color)
                PrintIcon(.forward, size: 12)
                    .rotationEffect(.degrees(-90))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 13)
            .frame(minHeight: 38)
            .background(PrintPlate(face: Theme.card, side: Theme.edge, depth: 3, radius: 12, line: 1.6, ink: Theme.cardLine, seed: 99))
            // A little more to hit than to see.
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Balance score \(island.score) out of 100, \(island.verdict.word)")
        .accessibilityHint("Shows the details")
    }
}

/// Brings back the island a shuffle has just replaced.
private struct UndoButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                PrintIcon(.undo, size: 16)
                    .foregroundStyle(Theme.accent)
                Text("Undo")
                    .type(15, .bold)
                    .foregroundStyle(Theme.strong)
            }
            .padding(.horizontal, 13)
            .frame(minHeight: 38)
            .background(PrintPlate(face: Theme.card, side: Theme.edge, depth: 3, radius: 12, line: 1.6, ink: Theme.cardLine, seed: 97))
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Brings back the island before")
    }
}

extension View {
    /// Asks before a new island takes the place of one that is being set up.
    func startOver(isPresented: Binding<Bool>, action: @escaping () -> Void) -> some View {
        alert("Start over with a new island?", isPresented: isPresented) {
            Button("New island", role: .destructive, action: action)
            Button("Keep this one", role: .cancel) {}
        } message: {
            Text("The setup is under way. A new island starts it over.")
        }
    }
}

/// The balance details, in a sheet just tall enough to hold them.
private struct ScoreSheet: View {
    let island: Island
    @State private var height: CGFloat = 220

    var body: some View {
        ScorePanel(island: island)
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 4)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { geo in
                Color.clear.preference(key: SheetHeight.self, value: geo.size.height)
            })
            .onPreferenceChange(SheetHeight.self) { height = $0 }
            .presentationDetents([.height(height)])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.card)
    }
}

/// The height a sheet's content asks for, so the sheet can be just as tall.
struct SheetHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    // Views that do not measure report the default; the measured height is the largest.
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// "Balance 91/100" with the pip spread per resource.
private struct ScorePanel: View {
    let island: Island

    var body: some View {
        let m = island.metrics
        let (color, verdict) = island.verdict
        let top = max(1, Terrain.resources.map { m.pips[$0] ?? 0 }.max() ?? 1)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Balance").sectionLabel()
                Text(verbatim: "\(island.score)")
                    .display(34)
                    .foregroundStyle(color)
                Text(verbatim: "/100")
                    .type(15)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text(verdict)
                    .type(13, .bold)
                    .foregroundStyle(color)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(PrintPlate(face: Theme.well, radius: 9, line: 1.6, ink: color, seed: 65))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Balance score \(island.score) out of 100, \(verdict)")

            HStack(alignment: .top, spacing: 10) {
                ForEach(Terrain.resources, id: \.self) { terrain in
                    let pips = m.pips[terrain] ?? 0
                    VStack(alignment: .leading, spacing: 5) {
                        (Text(terrain.info.resource).foregroundColor(Theme.soft) + Text(verbatim: " \(pips)").fontWeight(.bold))
                            .type(13)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        PrintMeter(share: CGFloat(pips) / CGFloat(top), color: terrain.info.face)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(terrain.info.resource): " + String(localized: "\(pips) pips")))
                }
            }

            Text([String(localized: "Spiral layout"), String(localized: "6 and 8 apart"),
                  m.clumped ? String(localized: "Some clustering") : String(localized: "Little clustering")].joined(separator: " · "))
                .type(13)
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
    }
}

/// "Step 9 / 21": the piece to place now and where it goes.
private struct StepPanel: View {
    let island: Island
    let step: Int
    /// Which stop of the setup this is, and how many there are.
    let stop: Int
    let stops: Int
    let stage: SetupStage
    let look: Look

    var body: some View {
        let count = island.tiles.count
        let left = stops - stop - 1
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Step \(stop + 1) / \(stops)").sectionLabel()
                Spacer()
                Text(left > 0 ? "\(left) steps left" : "Last step")
                    .type(12)
                    .foregroundStyle(Theme.muted)
            }
            PrintMeter(share: CGFloat(stop + 1) / CGFloat(stops))
            .accessibilityHidden(true)

            if case .row(let row) = stage {
                self.row(row)
            } else if step < count {
                let tile = island.tiles[step], cell = island.geometry.cells[step], info = tile.terrain.info
                HStack(spacing: 14) {
                    TileThumb(tile: tile, look: look)
                        .frame(width: 58, height: 66)
                        .accessibilityHidden(true)
                    piece(name: info.name, detail: look == .set3d ? PieceArt.designName(tile) : info.resource,
                          place: String(localized: "Row \(cell.row + 1) · spot \(cell.col + 1) from the left"))
                }
            } else if step == count {
                tokens
            } else {
                HStack(spacing: 14) {
                    PortChip(type: .any, size: 50)
                        .frame(width: 58)
                        .accessibilityHidden(true)
                    piece(name: String(localized: "Ports"), detail: String(localized: "\(island.ports.count) pieces"),
                          place: String(localized: "Place them on the coast as on the map."))
                }
            }
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .card(radius: 20)
    }

    /// A whole row, in the order it lies on the table.
    private func row(_ row: Int) -> some View {
        let cells = island.geometry.cells
        let tiles = cells.indices.filter { cells[$0].row == row }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Row \(row + 1)")
                    .display(22)
                Text("Lay them from left to right.")
                    .type(14)
                    .foregroundStyle(Theme.soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            HStack(alignment: .top, spacing: 6) {
                ForEach(tiles, id: \.self) { index in
                    let tile = island.tiles[index]
                    VStack(spacing: 3) {
                        TileThumb(tile: tile, look: look)
                            .aspectRatio(58.0 / 66.0, contentMode: .fit)
                            .frame(maxWidth: 58)
                            .accessibilityHidden(true)
                        Text(tile.terrain.info.name)
                            .type(12, .semibold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// The tokens in the order they are laid: A first, along the path on the map.
    private var tokens: some View {
        let deserts = island.tiles.filter { $0.terrain == .desert }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Number tokens")
                    .display(22)
                Text("\(island.tokenCells.count) tokens")
                    .type(13)
                    .foregroundStyle(Theme.muted)
            }
            Text(deserts > 1 ? "Start at A, follow the yellow path and lay them in letter order. Skip the deserts."
                 : "Start at A, follow the yellow path and lay them in letter order. Skip the desert.")
                .type(14)
                .foregroundStyle(Theme.soft)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(island.tokenCells, id: \.self) { cell in
                        let tile = island.tiles[cell]
                        VStack(spacing: 3) {
                            Text(verbatim: tile.letter)
                                .type(12, .heavy)
                                .foregroundStyle(Theme.accent)
                            NumberToken(number: tile.number, size: 32)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Token \(tile.letter): \(tile.number)")
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    private func piece(name: String, detail: String, place: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .display(24)
                Text(detail)
                    .type(13)
                    .foregroundStyle(Theme.muted)
            }
            Text(place)
                .type(14)
                .foregroundStyle(Theme.soft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    /// Out of sight and out of reach, but still taking up its room.
    @ViewBuilder func shown(_ yes: Bool) -> some View {
        if yes { self } else { hidden() }
    }
}

private struct DonePanel: View {
    var body: some View {
        HStack(spacing: 14) {
            // The game's emblem signs off the set-up.
            Image("CatanEmblem")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 62, height: 62)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Have a good game!")
                    .display(24)
                Text("When the game ends, add the winner and a photo to Memories.")
                    .type(14)
                    .foregroundStyle(Theme.soft)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.text)
        .padding(16)
        .card(radius: 20)
    }
}
