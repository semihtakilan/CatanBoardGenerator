import SwiftUI
import BoardCore

/// A game that can be kept between launches, with its players at the table by name.
protocol KeptGame: Codable {
    mutating func rename(_ old: String, to new: String)
}

extension Cascadia.Game: KeptGame {}
extension Yazboz.Pads: KeptGame {}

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

typealias CascadiaStore = GameKeeper<Cascadia.Game>
typealias YazbozStore = GameKeeper<Yazboz.Pads>

extension GameKeeper where Game == Yazboz.Pads {
    /// Lays a new pad on the table.
    func put(_ pad: Yazboz.Game) {
        var pads = game ?? Yazboz.Pads()
        pads[pad.kind] = pad
        start(pads)
    }

    func edit(_ kind: Yazboz.Kind, _ write: (inout Yazboz.Game) -> Void) {
        change { pads in
            guard var pad = pads[kind] else { return }
            write(&pad)
            pads[kind] = pad
        }
    }

    /// The pad is saved or given up.
    func tearOff(_ kind: Yazboz.Kind) { change { $0[kind] = nil } }
}
