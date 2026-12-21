import SwiftUI
import BoardCore

/// The generated island: overview, the step-by-step setup, and the "ready" state that
/// leads on to adding a memory. Tonight's island is the first thing the app shows; its
/// settings open in a sheet. The balance score waits behind a small button, so the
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
                // Not reached: the app builds an island on its first launch.
                ContentUnavailableView("Henüz ada yok", systemImage: "hexagon")
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        // The tabs show with tonight's island at rest; the setup and a past island have the
        // screen to themselves.
        .toolbar(isPast || phase != .overview ? .hidden : .visible, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // Tonight's island at rest is the first screen, with nowhere to go back to.
                if isPast || phase != .overview {
                    Button(action: back) {
                        Image(systemName: "chevron.left").fontWeight(.semibold)
                    }
                    .accessibilityLabel(backLabel)
                }
            }
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(title)
                        .font(.display(17, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    if let config {
                        Text(config.label)
                            .font(.system(size: 12))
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
                        Image(systemName: "slider.horizontal.3").fontWeight(.semibold)
                    }
                    .accessibilityLabel("Ada ayarları")
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            if let config {
                IslandSettingsSheet(current: config, avoidClustersSetting: app.avoidClusters)
            }
        }
        .sheet(isPresented: $showForm) {
            MemoryFormView(offeredBoard: config) {
                phase = .overview
                app.showMemories()
            }
        }
    }

    // MARK: Layout

    /// The setup runs through every tile, the numbered spiral, then ports.
    private func stage(_ step: Int, _ island: Island) -> SetupStage {
        let tiles = island.tiles.count
        return step < tiles ? .tile(step) : (step == tiles ? .tokens : .ports)
    }

    private func content(_ island: Island) -> some View {
        let total = island.tiles.count + 2
        let current = min(max(step, 0), total - 1)
        return VStack(spacing: 12) {
            ChoicePills(options: [(Look.set3d, "3D set"), (Look.classic, "Klasik")], selection: $app.look, compact: true)
                .frame(maxWidth: 230)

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

            switch phase {
            case .overview:
                HStack(spacing: 10) {
                    if !isPast {
                        Button {
                            app.shuffle()
                        } label: {
                            Label("Karıştır", systemImage: "shuffle")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    Button {
                        step = current
                        phase = .setup
                    } label: {
                        Label(current > 0 ? "Devam et" : "Adım adım kur", systemImage: "list.number")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            case .setup:
                StepPanel(island: island, step: current, look: app.look)
                HStack(spacing: 10) {
                    Button(current == 0 ? "Vazgeç" : "Geri") {
                        if current == 0 { phase = .overview } else { step = current - 1 }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button(current >= total - 1 ? "Bitti" : "Sonraki") {
                        if current >= total - 1 {
                            step = 0
                            phase = .done
                        } else {
                            step = current + 1
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            case .done:
                DonePanel()
                HStack(spacing: 10) {
                    Button("Tahtaya dön") { phase = .overview }
                        .buttonStyle(SecondaryButtonStyle())
                    Button {
                        showForm = true
                    } label: {
                        Label("Anı ekle", systemImage: "crown.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .sensoryFeedback(.selection, trigger: current)
        .sensoryFeedback(.impact, trigger: island.config.seed)
        .sheet(isPresented: $showScore) {
            ScoreSheet(island: island)
        }
    }

    // MARK: Header

    private var title: String {
        switch phase {
        case .setup: return "Adım adım kurulum"
        case .done: return "Ada hazır"
        case .overview:
            if case .pastBoard(_, let date) = route { return "\(date.shortTurkish) adası" }
            return "Bu akşamın adası"
        }
    }

    private var backLabel: String {
        switch phase {
        case .setup: return "Kurulumdan çık"
        case .done: return "Tahtaya dön"
        case .overview: return "Anıya dön"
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
        score >= 85 ? (Theme.good, "Çok dengeli") : (score >= 70 ? (Theme.crown, "Dengeli") : (Theme.warn, "Şansa kalmış"))
    }
}

/// "Denge 92": the score at a glance. Tapping it opens the details.
private struct ScoreButton: View {
    let island: Island
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text("Denge").sectionLabel()
                Text("\(island.score)")
                    .font(.display(19))
                    .foregroundStyle(island.verdict.color)
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 13)
            .frame(height: 38)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
            .shadow(color: Theme.chocolate.opacity(0.10), radius: 6, y: 2)
            // A little more to hit than to see.
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Denge puanı \(island.score) üzerinden 100, \(island.verdict.word)")
        .accessibilityHint("Ayrıntıları gösterir")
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

/// "Denge 91/100" with the pip spread per resource.
private struct ScorePanel: View {
    let island: Island

    var body: some View {
        let m = island.metrics
        let (color, verdict) = island.verdict
        let top = max(1, Terrain.resources.map { m.pips[$0] ?? 0 }.max() ?? 1)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Denge").sectionLabel()
                Text("\(island.score)")
                    .font(.display(34))
                    .foregroundStyle(color)
                Text("/100")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text(verdict)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(color.opacity(0.13), in: Capsule())
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Denge puanı \(island.score) üzerinden 100, \(verdict)")

            HStack(alignment: .top, spacing: 10) {
                ForEach(Terrain.resources, id: \.self) { terrain in
                    let pips = m.pips[terrain] ?? 0
                    VStack(alignment: .leading, spacing: 5) {
                        (Text(terrain.info.resource).foregroundColor(Theme.soft) + Text(" \(pips)").fontWeight(.bold))
                            .font(.system(size: 13))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        GeometryReader { geo in
                            Capsule().fill(Theme.well)
                            Capsule().fill(terrain.info.face).frame(width: geo.size.width * CGFloat(pips) / CGFloat(top))
                        }
                        .frame(height: 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(terrain.info.resource): \(pips) nokta")
                }
            }

            Text(["Spiral dizilim", "6 ve 8 ayrı", m.clumped ? "Kümelenme var" : "Kümelenme düşük"].joined(separator: " · "))
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
    }
}

/// "Adım 9 / 21": the piece to place now and where it goes.
private struct StepPanel: View {
    let island: Island
    let step: Int
    let look: Look

    var body: some View {
        let count = island.tiles.count
        let total = count + 2
        let left = total - step - 1
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Adım \(step + 1) / \(total)").sectionLabel()
                Spacer()
                Text(left > 0 ? "\(left) adım kaldı" : "Son adım")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            GeometryReader { geo in
                Capsule().fill(Theme.well)
                Capsule().fill(Theme.accent).frame(width: geo.size.width * CGFloat(step + 1) / CGFloat(total))
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            if step < count {
                let tile = island.tiles[step], cell = island.geometry.cells[step], info = tile.terrain.info
                HStack(spacing: 14) {
                    TileThumb(tile: tile, look: look)
                        .frame(width: 58, height: 66)
                        .accessibilityHidden(true)
                    piece(name: info.name, detail: look == .set3d ? PieceArt.designName(tile) : info.resource,
                          place: "\(cell.row + 1). sıra · soldan \(cell.col + 1). yer")
                }
            } else if step == count {
                tokens
            } else {
                HStack(spacing: 14) {
                    PortChip(type: .any, size: 50)
                        .frame(width: 58)
                        .accessibilityHidden(true)
                    piece(name: "Limanlar", detail: "\(island.ports.count) adet", place: "Haritadaki gibi kıyıya diz.")
                }
            }
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .card(radius: 20)
    }

    /// The tokens in the order they are laid: A first, along the path on the map.
    private var tokens: some View {
        let deserts = island.tiles.filter { $0.terrain == .desert }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Sayı pulları")
                    .font(.display(22))
                Text("\(island.tokenCells.count) pul")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            Text("A'dan başla, sarı yolu izle, harf sırasıyla diz. \(deserts > 1 ? "Çölleri" : "Çölü") atla.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.soft)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(island.tokenCells, id: \.self) { cell in
                        let tile = island.tiles[cell]
                        VStack(spacing: 3) {
                            Text(tile.letter)
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(Theme.accent)
                            NumberToken(number: tile.number, size: 32)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(tile.letter) pulu: \(tile.number)")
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
                    .font(.display(24))
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            Text(place)
                .font(.system(size: 14))
                .foregroundStyle(Theme.soft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DonePanel: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.good)
                .frame(width: 52, height: 52)
                .background(Theme.good.opacity(0.15), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("İyi oyunlar!")
                    .font(.display(24))
                Text("Oyun bitince kazananı ve fotoğrafı Anılar'a ekle.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.soft)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.text)
        .padding(16)
        .card(radius: 20)
    }
}
