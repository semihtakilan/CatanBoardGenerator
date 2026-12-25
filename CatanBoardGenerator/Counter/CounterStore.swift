import SwiftUI
import BoardCore

/// The game being counted tonight. Saved on every change, so closing the app in the
/// middle of a game loses nothing: the counter opens on the same round.
final class CounterStore: ObservableObject {
    @Published private(set) var game: Flip7.Game? { didSet { save() } }

    private let defaults: UserDefaults
    private var renames: NSObjectProtocol?
    private static let key = "counter.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.game = defaults.data(forKey: CounterStore.key).flatMap { try? JSONDecoder().decode(Flip7.Game.self, from: $0) }
        // A player renamed in the middle of a game keeps their seat and their points.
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
            defaults.set(data, forKey: CounterStore.key)
        } else {
            defaults.removeObject(forKey: CounterStore.key)
        }
    }

    func start(players: [String]) {
        guard players.count >= 2 else { return }
        game = Flip7.Game(players: players)
    }

    func set(_ hand: Flip7.Hand?, for index: Int) {
        game?.set(hand, for: index)
    }

    func closeRound() {
        game?.closeRound()
    }

    func reopenRound() {
        game?.reopenRound()
    }

    /// The game is over or given up: the counter is free for the next one.
    func clear() {
        game = nil
    }
}
