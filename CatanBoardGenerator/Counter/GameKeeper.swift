import SwiftUI
import BoardCore

/// A game that can be kept between launches, with its players at the table by name.
protocol KeptGame: Codable {
    mutating func rename(_ old: String, to new: String)
}

extension Okey.Game: KeptGame {}
extension Okey101.Game: KeptGame {}
extension Cascadia.Game: KeptGame {}

/// The game of one kind being scored tonight. Saved on every change, so closing the app
/// half way loses nothing.
final class GameKeeper<Game: KeptGame>: ObservableObject {
    @Published private(set) var game: Game? { didSet { save() } }

    private let key: String
    private let defaults: UserDefaults
    private var renames: NSObjectProtocol?

    init(key: String, defaults: UserDefaults = .standard) {
        self.key = key
        self.defaults = defaults
        self.game = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Game.self, from: $0) }
        // A player renamed in the middle of a game keeps their seat and their points.
        renames = NotificationCenter.default.addObserver(forName: Player.renamed, object: nil, queue: .main) { [weak self] note in
            guard let old = note.userInfo?["old"] as? String, let new = note.userInfo?["new"] as? String else { return }
            self?.change { $0.rename(old, to: new) }
        }
    }

    deinit {
        if let renames { NotificationCenter.default.removeObserver(renames) }
    }

    private func save() {
        if let game, let data = try? JSONEncoder().encode(game) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    func start(_ new: Game) { game = new }

    func change(_ edit: (inout Game) -> Void) {
        guard var changed = game else { return }
        edit(&changed)
        game = changed
    }

    /// The game is saved or given up: the table is free for the next one.
    func clear() { game = nil }
}

typealias OkeyStore = GameKeeper<Okey.Game>
typealias Okey101Store = GameKeeper<Okey101.Game>
typealias CascadiaStore = GameKeeper<Cascadia.Game>
