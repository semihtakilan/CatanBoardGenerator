import Foundation

/// One thing a party keeps on its server, as the server's table has it.
public protocol PartyRow: Codable, Equatable, Sendable {
    static var table: String { get }
    var partyID: String { get }
    var id: String { get }
    /// The party's count when this version was written. The server gives it; a phone
    /// sends it back to say which version its change was made on.
    var seq: Int { get set }
    /// Set on what is gone: the row stays as an empty shell so every phone hears of it.
    var deletedAt: Date? { get set }
}

extension PartyServer {
    public struct Profile: Codable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var photo: String?

        public init(id: String, name: String, photo: String? = nil) {
            self.id = id
            self.name = name
            self.photo = photo
        }
    }

    public struct Party: Codable, Equatable, Sendable {
        public var id: String
        public var title: String
        public var founder: String
        /// What the invitation link carries. Whoever holds it gets in.
        public var invite: String
        public var seq: Int
    }

    public struct Player: PartyRow {
        public static let table = "players"
        public var partyID: String
        public var id: String
        /// The member this player is. Nil for a guest, who has no account.
        public var profileID: String?
        public var name: String
        public var photo: String?
        public var createdAt: Date
        public var modifiedAt: Date
        public var seq: Int
        public var deletedAt: Date?

        public init(partyID: String, id: String, profileID: String? = nil, name: String, photo: String? = nil,
                    createdAt: Date, modifiedAt: Date, seq: Int = 0, deletedAt: Date? = nil) {
            self.partyID = partyID
            self.id = id
            self.profileID = profileID
            self.name = name
            self.photo = photo
            self.createdAt = createdAt
            self.modifiedAt = modifiedAt
            self.seq = seq
            self.deletedAt = deletedAt
        }

        enum CodingKeys: String, CodingKey {
            case partyID = "party_id", id, profileID = "profile_id", name, photo
            case createdAt = "created_at", modifiedAt = "modified_at", seq, deletedAt = "deleted_at"
        }

        /// What a phone writes. A field it has emptied is sent as empty, or the server
        /// would keep the old one; the count and the mark of being gone are the server's.
        public func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: CodingKeys.self)
            try fields.encode(partyID, forKey: .partyID)
            try fields.encode(id, forKey: .id)
            try fields.encode(profileID, forKey: .profileID)
            try fields.encode(name, forKey: .name)
            try fields.encode(photo, forKey: .photo)
            try fields.encode(createdAt, forKey: .createdAt)
            try fields.encode(modifiedAt, forKey: .modifiedAt)
        }
    }

    public struct Memory: PartyRow {
        public static let table = "memories"
        public var partyID: String
        public var id: String
        public var authorID: String?
        public var authorName: String
        public var date: Date
        public var winner: String
        public var winnerID: String?
        public var players: [String]?
        public var playerIDs: [String]?
        public var title: String
        public var note: String
        /// The names of the photo's two files in the party's folder.
        public var photo: String?
        public var thumb: String?
        public var board: JSONValue?
        public var game: String?
        public var scores: JSONValue?
        public var createdAt: Date
        public var modifiedAt: Date
        public var seq: Int
        public var deletedAt: Date?

        public init(partyID: String, id: String, authorID: String? = nil, authorName: String = "", date: Date,
                    winner: String, winnerID: String? = nil, players: [String]? = nil, playerIDs: [String]? = nil,
                    title: String = "", note: String = "", photo: String? = nil, thumb: String? = nil,
                    board: JSONValue? = nil, game: String? = nil, scores: JSONValue? = nil,
                    createdAt: Date, modifiedAt: Date, seq: Int = 0, deletedAt: Date? = nil) {
            self.partyID = partyID
            self.id = id
            self.authorID = authorID
            self.authorName = authorName
            self.date = date
            self.winner = winner
            self.winnerID = winnerID
            self.players = players
            self.playerIDs = playerIDs
            self.title = title
            self.note = note
            self.photo = photo
            self.thumb = thumb
            self.board = board
            self.game = game
            self.scores = scores
            self.createdAt = createdAt
            self.modifiedAt = modifiedAt
            self.seq = seq
            self.deletedAt = deletedAt
        }

        enum CodingKeys: String, CodingKey {
            case partyID = "party_id", id, authorID = "author_id", authorName = "author_name", date, winner
            case winnerID = "winner_id", players, playerIDs = "player_ids", title, note, photo, thumb, board, game, scores
            case createdAt = "created_at", modifiedAt = "modified_at", seq, deletedAt = "deleted_at"
        }

        public func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: CodingKeys.self)
            try fields.encode(partyID, forKey: .partyID)
            try fields.encode(id, forKey: .id)
            try fields.encode(authorID, forKey: .authorID)
            try fields.encode(authorName, forKey: .authorName)
            try fields.encode(date, forKey: .date)
            try fields.encode(winner, forKey: .winner)
            try fields.encode(winnerID, forKey: .winnerID)
            try fields.encode(players, forKey: .players)
            try fields.encode(playerIDs, forKey: .playerIDs)
            try fields.encode(title, forKey: .title)
            try fields.encode(note, forKey: .note)
            try fields.encode(photo, forKey: .photo)
            try fields.encode(thumb, forKey: .thumb)
            try fields.encode(board, forKey: .board)
            try fields.encode(game, forKey: .game)
            try fields.encode(scores, forKey: .scores)
            try fields.encode(createdAt, forKey: .createdAt)
            try fields.encode(modifiedAt, forKey: .modifiedAt)
        }
    }

    public struct Comment: PartyRow {
        public static let table = "comments"
        public var partyID: String
        public var id: String
        public var memoryID: String
        public var authorID: String?
        public var authorName: String
        public var text: String
        public var createdAt: Date
        public var seq: Int
        public var deletedAt: Date?

        public init(partyID: String, id: String, memoryID: String, authorID: String? = nil, authorName: String = "",
                    text: String, createdAt: Date, seq: Int = 0, deletedAt: Date? = nil) {
            self.partyID = partyID
            self.id = id
            self.memoryID = memoryID
            self.authorID = authorID
            self.authorName = authorName
            self.text = text
            self.createdAt = createdAt
            self.seq = seq
            self.deletedAt = deletedAt
        }

        enum CodingKeys: String, CodingKey {
            case partyID = "party_id", id, memoryID = "memory_id", authorID = "author_id", authorName = "author_name"
            case text, createdAt = "created_at", seq, deletedAt = "deleted_at"
        }

        public func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: CodingKeys.self)
            try fields.encode(partyID, forKey: .partyID)
            try fields.encode(id, forKey: .id)
            try fields.encode(memoryID, forKey: .memoryID)
            try fields.encode(authorID, forKey: .authorID)
            try fields.encode(authorName, forKey: .authorName)
            try fields.encode(text, forKey: .text)
            try fields.encode(createdAt, forKey: .createdAt)
        }
    }

    /// What changed in a party after a count, at most 200 changes at a time.
    public struct Changes: Decodable, Equatable, Sendable {
        /// The party's count now.
        public var seq: Int
        /// The count these changes reach. Below `seq` there is more to ask for.
        public var upto: Int
        public var players: [Player]
        public var memories: [Memory]
        public var comments: [Comment]
    }

    /// What became of a change a phone sent.
    public enum Stored<Row: PartyRow>: Equatable, Sendable {
        case stored(Row)
        /// Another phone changed it first. The row as the party has it now, if it has one.
        case stale(Row?)
        /// The party's rules do not let this member write it.
        case refused(Row?)
    }
}

/// Any JSON, for the fields the server keeps whole without looking inside: a board, a scoreboard.
public enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .null
        } else if let bool = try? value.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let string = try? value.decode(String.self) {
            self = .string(string)
        } else if let array = try? value.decode([JSONValue].self) {
            self = .array(array)
        } else {
            self = .object(try value.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case .bool(let bool): try value.encode(bool)
        case .number(let number): try value.encode(number)
        case .string(let string): try value.encode(string)
        case .array(let array): try value.encode(array)
        case .object(let object): try value.encode(object)
        }
    }

    /// Nil when `data` is not JSON.
    public init?(data: Data) {
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        self = value
    }

    /// The same value as bytes, its keys in order so the same value gives the same bytes.
    public var data: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)) ?? Data("null".utf8)
    }
}

/// Times as the server writes them, to the millionth of a second. Foundation's own
/// reader keeps a thousandth and refuses a time written without a fraction, and the
/// server leaves the fraction out when it is zero.
enum Stamp {
    private static let whole: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func string(_ date: Date) -> String {
        let millionths = (date.timeIntervalSince1970 * 1_000_000).rounded()
        let seconds = (millionths / 1_000_000).rounded(.down)
        let text = whole.string(from: Date(timeIntervalSince1970: seconds))
        return String(text.dropLast()) + String(format: ".%06dZ", Int(millionths - seconds * 1_000_000))
    }

    static func date(_ text: String) -> Date? {
        guard let dot = text.firstIndex(of: ".") else { return whole.date(from: text) }
        let after = text[text.index(after: dot)...]
        let digits = after.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, let fraction = Double("0." + digits),
              let seconds = whole.date(from: String(text[..<dot]) + after.dropFirst(digits.count)) else { return nil }
        return seconds.addingTimeInterval(fraction)
    }
}

enum Coding {
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            let text = try value.decode(String.self)
            guard let date = Stamp.date(text) else {
                throw DecodingError.dataCorruptedError(in: value, debugDescription: "Not a time: \(text)")
            }
            return date
        }
        return decoder
    }()

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var value = encoder.singleValueContainer()
            try value.encode(Stamp.string(date))
        }
        return encoder
    }()
}
