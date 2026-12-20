import SwiftUI
import BoardCore

enum AppTab: Hashable {
    case board, memories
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
/// nothing: the island waits on the settings screen, setup progress included.
/// Earlier islands are not kept: a shuffle replaces the island for good.
final class AppState: ObservableObject {
    @Published var tab: AppTab = .board
    @Published var boardPath: [Route] = []
    @Published var memoriesPath = NavigationPath()

    @Published var pack: Pack { didSet { save() } }
    @Published var look: Look { didSet { save() } }
    @Published var mode: Mode { didSet { save() } }
    @Published var avoidClusters: Bool { didSet { save() } }
    @Published var shufflePorts: Bool { didSet { save() } }

    /// Tonight's island, once one has been built.
    @Published private(set) var island: IslandConfig?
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
        counter = saved.counter
    }

    private func save() {
        let saved = Saved(pack: pack, look: look, mode: mode, avoidClusters: avoidClusters,
                          shufflePorts: shufflePorts, island: island, setupStep: setupStep, counter: counter)
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: AppState.key)
        }
    }

    /// "19 parça · 3D set · Dengeli"
    var summary: String {
        [pack == .base ? "19 parça" : "30 parça", look == .set3d ? "3D set" : "Klasik", mode == .balanced ? "Dengeli" : "Rastgele"]
            .joined(separator: " · ")
    }

    /// Builds a new island from the current settings and opens it.
    func buildIsland() {
        makeIsland()
        boardPath = [.liveBoard]
    }

    /// A new island with these settings, for the board already on screen. The settings
    /// screen takes them too, so it always describes the island on the table.
    func rebuildIsland(pack: Pack, mode: Mode, avoidClusters: Bool, shufflePorts: Bool) {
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

    /// Back to the island already on the table.
    func openIsland() {
        guard island != nil else { return }
        boardPath = [.liveBoard]
    }

    /// A new island with the same settings.
    func shuffle() {
        guard var next = island else { return }
        counter += 1
        next.seed = counter
        island = next
        setupStep = 0
        save()
    }

    /// After a memory was added straight from the finished setup.
    func showMemories() {
        boardPath = []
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
