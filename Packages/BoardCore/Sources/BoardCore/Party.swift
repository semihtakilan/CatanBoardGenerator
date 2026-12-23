import Foundation

/// The rules of a party: a group of phones that share their players, the memories
/// recorded while together and the comments under them. They are kept apart from the
/// screens and from the network, so they can be tested on their own.
public enum PartyRules {
    private static let turkish = Locale(identifier: "tr_TR")

    /// Whether two names are the same player, whatever their capitals. Capitals are
    /// matched by Turkish rules and by the plain ones, whichever language the app is in:
    /// the names stay the same when the language changes.
    public static func sameName(_ a: String, _ b: String) -> Bool {
        a.lowercased(with: turkish) == b.lowercased(with: turkish) || a.lowercased() == b.lowercased()
    }

    // MARK: Who may change what

    /// A memory on this phone only is its owner's to change. A shared one is changed and
    /// deleted by whoever added it; one without a known author is open to everyone.
    public static func canChangeMemory(shared: Bool, author: String?, me: String?) -> Bool {
        guard shared, let author else { return true }
        return author == me
    }

    /// A member's own profile is theirs alone. A shared player who is nobody's profile
    /// (a guest without the app) can be changed by anyone in the party.
    public static func canChangePlayer(shared: Bool, owner: String?, me: String?) -> Bool {
        guard shared, let owner else { return true }
        return owner == me
    }

    /// Profiles are not deleted while their owner is in the party, not even by the owner:
    /// comments and memories point at them.
    public static func canDeletePlayer(shared: Bool, owner: String?) -> Bool {
        !(shared && owner != nil)
    }

    /// A comment is deleted by whoever wrote it.
    public static func canDeleteComment(author: String?, me: String?) -> Bool {
        guard let author, let me else { return false }
        return author == me
    }

    // MARK: Two phones changed the same thing

    /// The later change wins. Without a time on one side, the side that has one wins;
    /// with none at all the party's copy stays.
    public static func localWins(localChanged: Date?, partyChanged: Date?) -> Bool {
        switch (localChanged, partyChanged) {
        case let (local?, party?): return local > party
        case (.some, nil): return true
        default: return false
        }
    }

    // MARK: Rosters meeting

    /// A player as the roster rules see them.
    public struct Entry: Equatable, Sendable {
        public let id: String
        public let name: String
        public let owner: String?
        public let createdAt: Date
        public let shared: Bool

        public init(id: String, name: String, owner: String? = nil, createdAt: Date = Date(timeIntervalSince1970: 0), shared: Bool = false) {
            self.id = id
            self.name = name
            self.owner = owner
            self.createdAt = createdAt
            self.shared = shared
        }
    }

    /// Where a player arriving from the party lands on this phone's roster.
    public enum Landing: Equatable, Sendable {
        /// The phone already has this very player: take the party's values.
        case update(id: String)
        /// The phone has a player of its own with this name: they become the party's player.
        case adopt(id: String)
        /// Another shared player already carries this name. One of the two goes.
        case duplicate(of: String)
        /// Nobody like them here: a new player.
        case insert
    }

    public static func landing(of incoming: Entry, on roster: [Entry]) -> Landing {
        if let known = roster.first(where: { $0.id == incoming.id }) { return .update(id: known.id) }
        guard let namesake = roster.first(where: { sameName($0.name, incoming.name) }) else { return .insert }
        return namesake.shared ? .duplicate(of: namesake.id) : .adopt(id: namesake.id)
    }

    /// Of two shared players with one name, the one that stays. Every phone picks the same
    /// one: somebody's profile before a guest, then the older, then the lower id.
    public static func survivor(_ a: Entry, _ b: Entry) -> Entry {
        if (a.owner != nil) != (b.owner != nil) { return a.owner != nil ? a : b }
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt ? a : b }
        return a.id <= b.id ? a : b
    }

    /// The players a newcomer can say they are: the party's players that are nobody's
    /// profile yet, in the roster's order.
    public static func unclaimed(_ roster: [Entry]) -> [Entry] {
        roster.filter { $0.shared && $0.owner == nil }
    }

    // MARK: Comments

    public static let commentLimit = 500

    /// A typed comment made fit to keep: no blank ends, no longer than the limit. Nil
    /// when nothing is left.
    public static func tidyComment(_ typed: String) -> String? {
        let text = String(typed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(commentLimit))
        return text.isEmpty ? nil : text
    }
}
