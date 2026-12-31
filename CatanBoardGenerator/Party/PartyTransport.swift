import Foundation
import CloudKit
import BoardCore

/// The party this phone is in. Kept between launches.
struct PartyInfo: Codable, Equatable {
    /// Where the party lives in iCloud: a record zone in its founder's account.
    var zoneName: String
    var zoneOwner: String
    /// This phone's account founded the party.
    var isOwner: Bool
    /// This phone's iCloud user id: how the party tells its members apart.
    var me: String
    /// The link that lets someone in.
    var inviteURL: URL?
    /// The player that is this member's profile. Nil until they have said who they are.
    var myPlayerID: String?
    /// The party lives on the app's server and not in iCloud. Then `zoneName` is the
    /// party's id there, `zoneOwner` its founder and `me` this account's profile.
    var onServer: Bool?
}

/// An invitation link the user opened.
enum PartyInvitation {
    case cloud(CKShare.Metadata)
    /// To a party on the app's server: what its link carries.
    case server(String)
    /// The stand-in invitation of the tests.
    case test

    /// The zone of the party it invites to.
    var zoneName: String? {
        if case .cloud(let metadata) = self { return metadata.share.recordID.zoneID.zoneName }
        return nil
    }

    var isToServer: Bool {
        if case .server = self { return true }
        return false
    }

    /// It is the link of the party this phone is in already.
    func leads(to info: PartyInfo) -> Bool {
        switch self {
        case .cloud: return zoneName == info.zoneName
        case .server(let invite): return info.inviteURL.flatMap(ServerParty.invite(in:)) == invite
        case .test: return false
        }
    }
}

/// Invitations arrive from the system before the screens are up, and while they are.
enum PartyInbox {
    static let arrived = Notification.Name("PartyInbox.arrived")
    private(set) static var waiting: PartyInvitation?

    static func deliver(_ invitation: PartyInvitation) {
        waiting = invitation
        NotificationCenter.default.post(name: arrived, object: nil)
    }

    static func take() -> PartyInvitation? {
        defer { waiting = nil }
        return waiting
    }
}

enum PartyAvailability {
    case ready
    /// Nobody is signed in to iCloud on this phone.
    case noAccount
    /// iCloud is switched off for this phone or this app (Screen Time, a managed phone).
    case restricted
    /// iCloud could not say: no connection, most likely.
    case unknown
}

enum PartyError: Error {
    /// The invitation is to the party this account founded.
    case ownParty
    case badInvitation
}

/// The storage a party lives in. The app talks to iCloud through `CloudParty`; the tests
/// use a stand-in, so they need no account and no network.
@MainActor
protocol PartyTransport: AnyObject {
    var delegate: PartyTransportDelegate? { get set }
    func availability() async -> PartyAvailability
    func create(title: String) async throws -> PartyInfo
    /// Joins, and returns once what the party holds has been handed to the delegate.
    func join(_ invitation: PartyInvitation) async throws -> PartyInfo
    /// Picks up a party from an earlier launch.
    func resume(_ info: PartyInfo)
    /// Queues changes. They are sent when there is a connection.
    func send(saves: [PartyKey], deletes: [PartyKey])
    /// A change to this thing is queued and has not reached the party yet.
    func hasUnsent(_ key: PartyKey) -> Bool
    /// Fetches and sends now rather than when the system gets to it.
    func refresh() async
    /// A member leaves; the founder closes the party for everyone.
    func leave(_ info: PartyInfo) async throws
}

#if DEBUG
/// The party of the tests: it lives in memory and plays the friends' part. Chosen with
/// the `PARTY_TEST` launch value.
@MainActor
final class FakeParty: PartyTransport {
    weak var delegate: PartyTransportDelegate?
    private var commented: Set<String> = []
    private var friendJoined = false
    private let friend = "friend-1"

    func availability() async -> PartyAvailability { .ready }

    func create(title: String) async throws -> PartyInfo {
        PartyInfo(zoneName: "test-party", zoneOwner: "me", isOwner: true, me: "me",
                  inviteURL: URL(string: "https://www.icloud.com/share/test-party"), myPlayerID: nil)
    }

    /// The party being joined already has three players, one of them a member, and a
    /// memory with a comment under it.
    func join(_ invitation: PartyInvitation) async throws -> PartyInfo {
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSinceNow: -86_400))
        let players = [
            PartyItem.Player(id: "p-north", name: "North", createdAt: Date(timeIntervalSince1970: 1), ownerID: friend),
            PartyItem.Player(id: "p-south", name: "South", createdAt: Date(timeIntervalSince1970: 2)),
            PartyItem.Player(id: "p-east", name: "East", createdAt: Date(timeIntervalSince1970: 3)),
        ]
        let memory = PartyItem.Memory(id: "m-harbour", date: day, winner: "South", players: ["North", "South", "East"],
                                      title: "Harbour race", note: "South took the last port.", createdAt: day,
                                      authorID: friend, authorName: "North", modifiedAt: day)
        let comment = PartyItem.Comment(id: "c-rematch", memoryID: "m-harbour", authorID: friend, authorName: "North",
                                        text: "Rematch on Friday!", createdAt: day.addingTimeInterval(3600))
        delegate?.partyReceived(players.map(PartyItem.player) + [.memory(memory), .comment(comment)], deleted: [])
        return PartyInfo(zoneName: "test-party", zoneOwner: friend, isOwner: false, me: "me",
                         inviteURL: URL(string: "https://www.icloud.com/share/test-party"), myPlayerID: nil)
    }

    func resume(_ info: PartyInfo) {}

    /// Takes everything at once, then lets the friend answer: a friend claims a free
    /// player once the founder has a profile, and comments on each new memory.
    func send(saves: [PartyKey], deletes: [PartyKey]) {
        guard let delegate else { return }
        var answers: [PartyItem] = []
        for key in saves {
            guard let item = delegate.partyItem(for: key) else { continue }
            delegate.partyStored(key, meta: Data("stored".utf8))
            switch item {
            case .memory(let memory) where memory.authorID == "me" && !commented.contains(memory.id):
                commented.insert(memory.id)
                answers.append(.comment(.init(id: "c-" + memory.id, memoryID: memory.id, authorID: friend,
                                              authorName: "North", text: "Rematch on Friday!", createdAt: Date())))
            default:
                break
            }
        }
        if !friendJoined {
            let roster = saves.compactMap { key -> PartyItem.Player? in
                if case .player(let player)? = delegate.partyItem(for: key) { return player }
                return nil
            }
            if roster.contains(where: { $0.ownerID == "me" }), var free = roster.first(where: { $0.ownerID == nil }) {
                friendJoined = true
                free.ownerID = friend
                free.modifiedAt = Date()
                answers.append(.player(free))
            }
        }
        delegate.partyActivity(busy: false, pending: 0)
        guard !answers.isEmpty else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            self.delegate?.partyReceived(answers, deleted: [])
        }
    }

    func hasUnsent(_ key: PartyKey) -> Bool { false }

    func refresh() async {}

    func leave(_ info: PartyInfo) async throws {}
}
#endif
