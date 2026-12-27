import SwiftUI
import BoardCore

enum AppTab: Hashable {
    case games, memories, players
}

/// What the games tab holds: a tool made for one game. Picking one opens it.
enum GameTool: Hashable {
    /// The choices the hex-tile game's island is built from.
    case island
    /// That island: its map, and its setup.
    case board
    /// The score counter for Flip 7.
    case flip7
    /// The end-of-game score sheet for Harmonies.
    case harmonies
    /// The score pad for Okey and 101 Okey.
    case okey
    /// The end-of-game score sheet for Cascadia.
    case cascadia
}

/// How the board is drawn. Each look has its own artwork: see `PieceArt`.
enum Look: String, Codable, CaseIterable {
    /// The owners' own printed set, drawn from its print files.
    case set3d
    /// A flat cardboard-style board.
    case classic
}

enum Route: Hashable {
    /// The island being set up tonight.
    case liveBoard
    /// The island of a past game, opened from a memory.
    case pastBoard(IslandConfig, Date)
}

/// Settings and tonight's island. Saved on every change, so closing the app loses
/// nothing: the board opens on the same island, setup progress included.
/// Earlier islands are not kept, but for a moment the one a shuffle replaced can be brought
/// back.
final class AppState: ObservableObject {
    @Published var tab: AppTab = .games
    @Published var memoriesPath = NavigationPath()
    /// The tool open on the games tab: none on its list, one inside a tool. It is not
    /// kept: the app always opens on the list of games.
    @Published var tools: [GameTool] = []

    @Published var pack: Pack { didSet { save() } }
    @Published var look: Look { didSet { save() } }
    @Published var mode: Mode { didSet { save() } }
    @Published var avoidClusters: Bool { didSet { save() } }
    @Published var shufflePorts: Bool { didSet { save() } }

    /// Tonight's island: none until the first one is built.
    @Published private(set) var island: IslandConfig?
    /// The island before this one, with its settings and its setup, while it can be brought back.
    @Published private(set) var before: Before?
    /// The setup shows a whole row of tiles at a time instead of one tile.
    @Published var rowByRow: Bool { didSet { save() } }

    struct Before {
        let island: IslandConfig, step: Int
        let pack: Pack, mode: Mode, avoidClusters: Bool, shufflePorts: Bool
    }
    /// Where the step-by-step setup was left.
    @Published var setupStep: Int { didSet { save() } }

    /// The last island seed handed out. Each new island takes the next one, so islands
    /// never repeat; the number itself is not shown.
    private var counter: Int

    private struct Saved: Codable {
        var pack: Pack = .base
        var look: Look = .set3d
        var mode: Mode = .balanced
        var avoidClusters = true
        var shufflePorts = true
        var island: IslandConfig?
        var setupStep = 0
        var counter = 0
        /// Not in what the versions before 1.2 saved.
        var rowByRow: Bool?
    }

    private let defaults: UserDefaults
    private static let key = "appState.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: AppState.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        pack = saved.pack
        look = saved.look
        mode = saved.mode
        avoidClusters = saved.avoidClusters
        shufflePorts = saved.shufflePorts
        island = saved.island
        setupStep = saved.setupStep
        rowByRow = saved.rowByRow ?? false
        counter = saved.counter
    }

    private func save() {
        let saved = Saved(pack: pack, look: look, mode: mode, avoidClusters: avoidClusters,
                          shufflePorts: shufflePorts, island: island, setupStep: setupStep, counter: counter, rowByRow: rowByRow)
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: AppState.key)
        }
    }

    /// A new island with these settings. They are kept for the islands after it.
    func rebuildIsland(pack: Pack, mode: Mode, avoidClusters: Bool, shufflePorts: Bool) {
        remember()
        self.pack = pack
        self.mode = mode
        self.avoidClusters = avoidClusters
        self.shufflePorts = shufflePorts
        makeIsland()
    }

    private func makeIsland() {
        counter += 1
        let balanced = mode == .balanced
        island = IslandConfig(pack: pack, mode: mode, avoidClusters: balanced && avoidClusters,
                              shufflePorts: shufflePorts, seed: counter)
        setupStep = 0
        save()
    }

    /// A new island with the same settings.
    func shuffle() {
        guard var next = island else { return }
        remember()
        counter += 1
        next.seed = counter
        island = next
        setupStep = 0
        save()
    }

    private func remember() {
        before = island.map {
            Before(island: $0, step: setupStep, pack: pack, mode: mode, avoidClusters: avoidClusters, shufflePorts: shufflePorts)
        }
    }

    /// Brings the island before back as it was, its half-done setup included.
    func bringBack() {
        guard let before else { return }
        pack = before.pack
        mode = before.mode
        avoidClusters = before.avoidClusters
        shufflePorts = before.shufflePorts
        island = before.island
        setupStep = before.step
        self.before = nil
    }

    func forgetBefore() {
        if before != nil { before = nil }
    }

    /// After a memory was added straight from the finished setup.
    func showMemories() {
        memoriesPath = NavigationPath()
        tab = .memories
    }
}

/// Islands are cheap to build, but views ask for the same one on every redraw.
final class IslandStore {
    static let shared = IslandStore()
    private var cache: [IslandConfig: Island] = [:]

    func island(for config: IslandConfig) -> Island {
        if let hit = cache[config] { return hit }
        if cache.count > 200 { cache.removeAll() }
        let island = Generator.make(config)
        cache[config] = island
        return island
    }
}
