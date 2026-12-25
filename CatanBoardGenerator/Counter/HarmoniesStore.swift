import SwiftUI
import BoardCore

/// The game of Harmonies being scored. Saved on every change, so closing the app half
/// way through the sheets loses nothing.
final class HarmoniesStore: ObservableObject {
    @Published private(set) var game: Harmonies.Game? { didSet { save() } }

    private let defaults: UserDefaults
    private var renames: NSObjectProtocol?
    private static let key = "harmonies.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.game = defaults.data(forKey: HarmoniesStore.key).flatMap { try? JSONDecoder().decode(Harmonies.Game.self, from: $0) }
        // A player renamed in the middle of the scoring keeps their sheet.
        renames = NotificationCenter.default.addObserver(forName: Player.renamed, object: nil, queue: .main) { [weak self] note in
            guard let old = note.userInfo?["old"] as? String, let new = note.userInfo?["new"] as? String else { return }
            self?.game?.rename(old, to: new)
        }
    }

    deinit {
        if let renames { NotificationCenter.default.removeObserver(renames) }
    }

    private func save() {
        if let game, let data = try? JSONEncoder().encode(game) {
            defaults.set(data, forKey: HarmoniesStore.key)
        } else {
            defaults.removeObject(forKey: HarmoniesStore.key)
        }
    }

    func start(players: [String], side: Harmonies.Side) {
        guard players.count >= 2, players.count <= Harmonies.maxPlayers else { return }
        game = Harmonies.Game(players: players, side: side)
    }

    func set(_ sheet: Harmonies.Sheet?, for index: Int) { game?.set(sheet, for: index) }
    func setCubes(_ count: Int, for index: Int) { game?.setCubes(count, for: index) }
    func name(_ player: String) { game?.name(player) }
    func close() { game?.close() }
    func reopen() { game?.reopen() }

    /// The game is saved or given up: the sheet is free for the next one.
    func clear() {
        game = nil
    }
}
