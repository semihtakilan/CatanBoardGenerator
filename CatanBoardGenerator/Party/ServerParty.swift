import UIKit
import BoardCore

/// A party kept on the app's own server, so friends on any phone can be in it.
///
/// The server holds the party's rows and photos and enforces who may write what.
/// `PartySync` does the asking, the sending and the settling of two phones' changes;
/// this class turns a party of the server into what the app calls a party, and keeps
/// what has to outlast the app in a file.
@MainActor
final class ServerParty: PartyTransport {
    weak var delegate: PartyTransportDelegate? {
        didSet { sync.delegate = delegate }
    }

    private let server: PartyServer
    private let sync: PartySync
    private var polling: Task<Void, Never>?

    /// The server sends no word when something changes, so the app asks while it is in front.
    private static let pause: UInt64 = 45_000_000_000

    init(server: PartyServer) {
        self.server = server
        sync = PartySync(backend: server, photos: .pressed)
        sync.signedOut = { Account.shared.lost() }
        sync.keep = { [stateURL] state in
            if let state, let data = try? JSONEncoder().encode(state) {
                try? data.write(to: stateURL, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: stateURL)
            }
        }
    }

    /// The link a friend opens to get in: a page of the app's site with a button that
    /// opens the app. What lets them in is after the "#", which a browser keeps to
    /// itself: the site that shows the page never sees it.
    nonisolated static func link(invite: String) -> URL? {
        URL(string: "https://semihtakilan.github.io/CatanBoardGenerator/join/#" + invite)
    }

    /// What a link of the party carries, if this is one: the page's address, or the
    /// app's own "tablefolk://join#…" that the page's button opens.
    nonisolated static func invite(in link: URL) -> String? {
        let page = link.scheme == "https" && link.host == "semihtakilan.github.io" && link.path.contains("/join")
        let own = link.scheme == "tablefolk" && link.host == "join"
        guard page || own, let invite = link.fragment, !invite.isEmpty, invite.count <= 64,
              invite.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return invite
    }

    // MARK: PartyTransport

    func availability() async -> PartyAvailability {
        await server.session == nil ? .noAccount : .ready
    }

    func create(title: String) async throws -> PartyInfo {
        try await Account.shared.ensureProfile()
        let party = try await server.createParty(title: title)
        let info = try await self.info(of: party)
        begin(.init(party: party.id))
        return info
    }

    func join(_ invitation: PartyInvitation) async throws -> PartyInfo {
        guard case .server(let invite) = invitation else { throw PartyError.badInvitation }
        // The founder's own link on another phone of theirs opens the party there too.
        try await Account.shared.ensureProfile()
        let party = try await server.joinParty(invite: invite)
        let info = try await self.info(of: party)
        begin(.init(party: party.id))
        // What the party holds so far, before the newcomer is asked who they are.
        await sync.refresh()
        return info
    }

    func resume(_ info: PartyInfo) {
        let kept = (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode(PartySync.State.self, from: $0) }
        // A file from another party says nothing about this one: it is read from its start.
        begin(kept?.party == info.zoneName ? kept! : .init(party: info.zoneName))
        Task { await sync.refresh() }
    }

    func send(saves: [PartyKey], deletes: [PartyKey]) {
        sync.send(saves: saves, deletes: deletes)
    }

    func hasUnsent(_ key: PartyKey) -> Bool {
        sync.hasUnsent(key)
    }

    func refresh() async {
        await sync.refresh()
    }

    func leave(_ info: PartyInfo) async throws {
        // A party that is gone already cannot be left, and need not be.
        if try await server.changes(in: info.zoneName, since: 0) != nil {
            if info.isOwner {
                try await server.closeParty(info.zoneName)
            } else {
                try await server.removeMember(info.me, from: info.zoneName)
            }
        }
        end()
    }

    /// The account is gone, and its place in the party with it: nothing is left to say
    /// to the server.
    func forget() {
        end()
    }

    // MARK: Plumbing

    private var stateURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("party-server.json")
    }

    private func info(of party: PartyServer.Party) async throws -> PartyInfo {
        guard let me = await server.session?.userID else { throw ServerError.signedOut }
        return PartyInfo(zoneName: party.id, zoneOwner: party.founder, isOwner: party.founder == me, me: me,
                         inviteURL: ServerParty.link(invite: party.invite), myPlayerID: nil, onServer: true)
    }

    private func begin(_ state: PartySync.State) {
        sync.start(state)
        polling?.cancel()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: ServerParty.pause)
                guard let self, self.sync.state != nil else { return }
                if UIApplication.shared.applicationState == .active { await self.sync.refresh() }
            }
        }
    }

    private func end() {
        polling?.cancel()
        polling = nil
        sync.stop()
    }
}
