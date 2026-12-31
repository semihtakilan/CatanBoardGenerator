import Foundation

/// One thing the party shares, by kind and lasting id.
public struct PartyKey: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case memory, player, comment
    }

    public let kind: Kind
    public let id: String

    public init(_ kind: Kind, _ id: String) {
        self.kind = kind
        self.id = id
    }
}

/// What travels between the phones of a party.
public enum PartyItem: Equatable, Sendable {
    case memory(Memory)
    case player(Player)
    case comment(Comment)

    public struct Memory: Equatable, Sendable {
        public var id: String
        public var date: Date
        public var winner: String
        public var players: [String]?
        public var title: String
        public var note: String
        public var photo: Data?
        public var board: Data?
        public var createdAt: Date
        public var authorID: String?
        public var authorName: String?
        public var modifiedAt: Date?
        public var meta: Data?
        /// A counted game: which one, and its scoreboard.
        public var game: String?
        public var scores: Data?
        /// The lasting ids of `players`, in their order, and of the winner. A party in
        /// iCloud does not carry them: each phone finds them on its own roster.
        public var playerIDs: [String]?
        public var winnerID: String?

        public init(id: String, date: Date, winner: String, players: [String]? = nil, title: String = "", note: String = "",
                    photo: Data? = nil, board: Data? = nil, createdAt: Date, authorID: String? = nil, authorName: String? = nil,
                    modifiedAt: Date? = nil, meta: Data? = nil, game: String? = nil, scores: Data? = nil,
                    playerIDs: [String]? = nil, winnerID: String? = nil) {
            self.id = id
            self.date = date
            self.winner = winner
            self.players = players
            self.title = title
            self.note = note
            self.photo = photo
            self.board = board
            self.createdAt = createdAt
            self.authorID = authorID
            self.authorName = authorName
            self.modifiedAt = modifiedAt
            self.meta = meta
            self.game = game
            self.scores = scores
            self.playerIDs = playerIDs
            self.winnerID = winnerID
        }
    }

    public struct Player: Equatable, Sendable {
        public var id: String
        public var name: String
        public var photo: Data?
        public var createdAt: Date
        public var ownerID: String?
        public var modifiedAt: Date?
        public var meta: Data?

        public init(id: String, name: String, photo: Data? = nil, createdAt: Date, ownerID: String? = nil,
                    modifiedAt: Date? = nil, meta: Data? = nil) {
            self.id = id
            self.name = name
            self.photo = photo
            self.createdAt = createdAt
            self.ownerID = ownerID
            self.modifiedAt = modifiedAt
            self.meta = meta
        }
    }

    public struct Comment: Equatable, Sendable {
        public var id: String
        public var memoryID: String
        public var authorID: String?
        public var authorName: String
        public var text: String
        public var createdAt: Date
        public var meta: Data?

        public init(id: String, memoryID: String, authorID: String? = nil, authorName: String, text: String,
                    createdAt: Date, meta: Data? = nil) {
            self.id = id
            self.memoryID = memoryID
            self.authorID = authorID
            self.authorName = authorName
            self.text = text
            self.createdAt = createdAt
            self.meta = meta
        }
    }

    public var key: PartyKey {
        switch self {
        case .memory(let memory): return PartyKey(.memory, memory.id)
        case .player(let player): return PartyKey(.player, player.id)
        case .comment(let comment): return PartyKey(.comment, comment.id)
        }
    }

    public var meta: Data? {
        switch self {
        case .memory(let memory): return memory.meta
        case .player(let player): return player.meta
        case .comment(let comment): return comment.meta
        }
    }

    public var photo: Data? {
        switch self {
        case .memory(let memory): return memory.photo
        case .player(let player): return player.photo
        case .comment: return nil
        }
    }
}

/// What the party's storage tells the app. All of it arrives on the main thread.
@MainActor
public protocol PartyTransportDelegate: AnyObject {
    /// The thing as this phone has it now. Nil when it is gone or no longer shared.
    func partyItem(for key: PartyKey) -> PartyItem?
    /// Changes made on the other phones.
    func partyReceived(_ items: [PartyItem], deleted: [PartyKey])
    /// The party has taken this phone's version; `meta` is its bookkeeping for the next change.
    func partyStored(_ key: PartyKey, meta: Data?)
    /// Another phone changed the same thing first. True when this phone's version should
    /// be sent again over it.
    func partyConflict(with item: PartyItem) -> Bool
    /// The party is gone: closed by its founder, or this phone's account changed.
    func partyEnded()
    func partyActivity(busy: Bool, pending: Int)
}
