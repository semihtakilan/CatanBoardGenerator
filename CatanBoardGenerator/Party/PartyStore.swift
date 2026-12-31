import SwiftUI
import SwiftData
import Network
import BoardCore

/// The party this phone is in, if any, and everything that crosses between the phone's
/// own data and the party: what to send after a change here, what to do with a change
/// from another phone, who may change what.
///
/// Without a party it does nothing and reaches for nothing: the app stays on the phone.
@MainActor
final class PartyStore: ObservableObject, PartyTransportDelegate {
    @Published private(set) var info: PartyInfo? {
        didSet { if info != oldValue { persist() } }
    }
    /// Members whose comments and memories this phone does not show. It is this
    /// phone's own choice: it never leaves the phone and changes nothing for the others.
    @Published private(set) var hidden: Set<String> {
        didSet { if hidden != oldValue { defaults.set(hidden.sorted(), forKey: PartyStore.hiddenKey) } }
    }
    @Published private(set) var busy = false
    @Published private(set) var pending = 0
    @Published private(set) var online = true
    /// The sheet a newcomer walks through.
    @Published var joining: Joining?
    /// Something the user should be told, shown as an alert.
    @Published var notice: Notice?

    enum Joining: String, Identifiable {
        /// A link to a party on the server was opened and nobody is signed in yet.
        case signingIn
        /// Talking to iCloud, or to the server.
        case working
        /// "Which one are you?"
        case choosing

        var id: String { rawValue }
    }

    struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    /// Who a member says they are: a player on the roster, or a new name.
    enum Profile {
        case player(Player)
        case new(String)
    }

    private let context: ModelContext
    private let defaults: UserDefaults
    private var transport: PartyTransport?
    private var transportOnServer = false
    /// An invitation that waits for its guest to sign in.
    private var waiting: PartyInvitation?
    private var monitor: NWPathMonitor?
    private static let key = "party.v1"
    private static let hiddenKey = "party.hidden.v1"

    init(context: ModelContext, defaults: UserDefaults = .standard) {
        self.context = context
        self.defaults = defaults
        let known = defaults.data(forKey: PartyStore.key).flatMap { try? JSONDecoder().decode(PartyInfo.self, from: $0) }
        info = known
        hidden = known == nil ? [] : Set(defaults.stringArray(forKey: PartyStore.hiddenKey) ?? [])
        giveLastingIDs()
        if seatEveryone() { save() }
        if let info {
            link().resume(info)
            watchConnection()
        }
        #if DEBUG
        // The tests' invitation: as if a friend's link had been opened.
        if info == nil, ProcessInfo.processInfo.environment["PARTY_TEST"] == "invite" {
            PartyInbox.deliver(.test)
        }
        #endif
    }

    /// Once the screens are up: wake on the party's changes, and take an invitation
    /// that opened the app.
    func launched() async {
        if info != nil { UIApplication.shared.registerForRemoteNotifications() }
        await open(PartyInbox.take())
    }

    // MARK: State

    var inParty: Bool { info != nil }
    /// The party is, or a party started now would be, on the app's server.
    var usesServer: Bool { info?.onServer ?? (Account.shared.server != nil) }
    var me: String? { info?.me }

    /// This member's own player.
    var myPlayer: Player? {
        guard let id = info?.myPlayerID else { return nil }
        return players().first { $0.uuid == id }
    }

    /// One line on how the party's copy and this phone's compare.
    var status: String {
        if !online {
            return pending > 0 ? String(localized: "Offline · \(pending) changes waiting") : String(localized: "Offline")
        }
        return busy || pending > 0 ? String(localized: "Syncing…") : String(localized: "Up to date")
    }

    func canChange(_ memory: GameMemory) -> Bool {
        PartyRules.canChangeMemory(shared: inParty && memory.isShared, author: memory.authorID, me: me)
    }

    func canChange(_ player: Player) -> Bool {
        PartyRules.canChangePlayer(shared: inParty && player.isShared, owner: player.ownerID, me: me)
    }

    func canDelete(_ player: Player) -> Bool {
        PartyRules.canDeletePlayer(shared: inParty && player.isShared, owner: player.ownerID)
    }

    func canDelete(_ comment: MemoryComment) -> Bool {
        inParty && PartyRules.canDeleteComment(author: comment.authorID, me: me)
    }

    func isMe(_ player: Player) -> Bool {
        guard let me, inParty else { return false }
        return player.ownerID == me
    }

    // MARK: Hiding and reporting

    /// Another member can be hidden; oneself cannot.
    func canHide(_ member: String?) -> Bool {
        guard inParty, let member else { return false }
        return member != me
    }

    func isHidden(_ member: String?) -> Bool {
        guard inParty, let member else { return false }
        return hidden.contains(member)
    }

    /// Their comments and the memories they added are no longer shown on this phone.
    func hide(_ member: String?) {
        guard canHide(member), let member else { return }
        hidden.insert(member)
    }

    func showAll() {
        hidden = []
    }

    func shows(_ memory: GameMemory) -> Bool {
        !(memory.isShared && isHidden(memory.authorID))
    }

    func shows(_ comment: MemoryComment) -> Bool {
        !isHidden(comment.authorID)
    }

    /// The memories this phone shows and counts: every list and every figure reads
    /// them through here, so they agree.
    func visible(_ memories: [GameMemory]) -> [GameMemory] {
        hidden.isEmpty || !inParty ? memories : memories.filter { shows($0) }
    }

    func visible(_ comments: [MemoryComment]) -> [MemoryComment] {
        hidden.isEmpty || !inParty ? comments : comments.filter { shows($0) }
    }

    /// Hands a report to the app's published contact: a message to an address, or the
    /// report on the clipboard and the page opened. `hiding` also hides its author.
    func report(_ report: PartyReport, hiding: Bool) {
        if hiding { hide(report.member) }
        let words = report.words
        let mail = PartyReport.contact.scheme == "mailto"
        var target = PartyReport.contact
        if mail, var parts = URLComponents(url: target, resolvingAgainstBaseURL: false) {
            parts.queryItems = [URLQueryItem(name: "subject", value: PartyReport.subject), URLQueryItem(name: "body", value: words)]
            target = parts.url ?? target
        } else {
            UIPasteboard.general.string = words
        }
        #if DEBUG
        // The tests stay in the app: nothing is opened. A page counts as opened, a
        // message as a phone with no mail app, so both notices are seen.
        if ProcessInfo.processInfo.environment["PARTY_TEST"] != nil {
            reported(opened: !mail, mail: mail, words: words)
            return
        }
        #endif
        UIApplication.shared.open(target) { opened in
            Task { @MainActor in self.reported(opened: opened, mail: mail, words: words) }
        }
    }

    private func reported(opened: Bool, mail: Bool, words: String) {
        if !opened {
            UIPasteboard.general.string = words
            notice = Notice(title: String(localized: "The report could not be opened"),
                            message: String(localized: "It is copied, ready to paste. Send it to \(PartyReport.contactWords)"))
        } else if !mail {
            notice = Notice(title: String(localized: "The report is copied"),
                            message: String(localized: "Paste it into a new issue on the support page. That page is public."))
        }
    }

    // MARK: Starting, joining, leaving

    func availability() async -> PartyAvailability {
        await link().availability()
    }

    /// Starts a party with this phone's roster. True when it worked.
    func create(as profile: Profile) async -> Bool {
        guard info == nil else { return false }
        do {
            var made = try await link().create(title: String(localized: "Tablefolk party"))
            let mine = player(for: profile, me: made.me)
            made.myPlayerID = mine.stableID
            info = made
            if made.onServer == true { Task { await Account.shared.rename(to: mine.name) } }
            // The whole roster goes to the party: the friends find themselves on it.
            let roster = players()
            let now = Date()
            for player in roster {
                player.shared = true
                player.modifiedAt = now
            }
            save()
            link().send(saves: roster.map { PartyKey(.player, $0.stableID) }, deletes: [])
            watchConnection()
            UIApplication.shared.registerForRemoteNotifications()
            return true
        } catch {
            drop()
            notice = Notice(title: String(localized: "The party could not be started"),
                            message: usesServer ? String(localized: "Check your connection and try again.")
                                : String(localized: "Check your connection and that you are signed in to iCloud, then try again."))
            return false
        }
    }

    /// Takes the invitation that is waiting, if there is one.
    func open(_ invitation: PartyInvitation?) async {
        guard let invitation else { return }
        if let info {
            // The link of the party this phone is already in changes nothing.
            if !invitation.leads(to: info) {
                notice = Notice(title: String(localized: "You are already in a party"),
                                message: String(localized: "Leave your party first to join another one."))
            }
            return
        }
        if invitation.isToServer {
            guard Account.shared.server != nil else {
                notice = Notice(title: String(localized: "Could not join the party"),
                                message: String(localized: "This version of the app cannot open this link yet."))
                return
            }
            // The party has to know who is joining.
            guard Account.shared.isSignedIn else {
                waiting = invitation
                joining = .signingIn
                return
            }
        }
        joining = .working
        do {
            var joined = try await link(onServer: invitation.isToServer).join(invitation)
            // Someone who was in this party before finds their profile waiting.
            if let mine = players().first(where: { $0.isShared && $0.ownerID == joined.me }) {
                joined.myPlayerID = mine.stableID
            }
            info = joined
            watchConnection()
            UIApplication.shared.registerForRemoteNotifications()
            joining = joined.myPlayerID == nil ? .choosing : nil
        } catch PartyError.ownParty {
            joining = nil
            drop()
            notice = Notice(title: String(localized: "This is your own party"),
                            message: String(localized: "Send the link to your friends: it lets them in."))
        } catch {
            joining = nil
            drop()
            notice = Notice(title: String(localized: "Could not join the party"),
                            message: invitation.isToServer ? String(localized: "Check your connection and open the link again. If it still fails, ask for a new link.")
                                : String(localized: "Check your connection and that you are signed in to iCloud, then open the link again."))
        }
    }

    /// The guest of a waiting invitation has signed in.
    func signedIn() async {
        let invitation = waiting
        waiting = nil
        if invitation == nil { joining = nil }
        await open(invitation)
    }

    /// "This is me."
    func claim(_ profile: Profile) {
        guard var current = info else { return }
        let mine = player(for: profile, me: current.me)
        current.myPlayerID = mine.stableID
        info = current
        save()
        link().send(saves: [PartyKey(.player, mine.stableID)], deletes: [])
        if current.onServer == true { Task { await Account.shared.rename(to: mine.name) } }
        joining = nil
    }

    /// A member leaves; the founder closes the party for everyone. What the party
    /// shared stays on this phone as its own. True when it worked.
    func leave() async -> Bool {
        guard let current = info else { return true }
        do {
            if !current.isOwner, let mine = myPlayer {
                // The profile goes back to being a player anyone can claim.
                mine.ownerID = nil
                mine.modifiedAt = Date()
                save()
                link().send(saves: [PartyKey(.player, mine.stableID)], deletes: [])
                await link().refresh()
            }
            try await link().leave(current)
            detach()
            return true
        } catch {
            if !current.isOwner, let mine = myPlayer {
                // Still a member: the profile is theirs again.
                mine.ownerID = current.me
                mine.modifiedAt = Date()
                save()
                link().send(saves: [PartyKey(.player, mine.stableID)], deletes: [])
            }
            notice = Notice(title: current.isOwner ? String(localized: "The party could not be closed") : String(localized: "Could not leave the party"),
                            message: String(localized: "Check your connection and try again."))
            return false
        }
    }

    // MARK: The account

    /// Somebody signed in on a phone that is in a party. The party knows this phone by
    /// the account it joined with: another one cannot carry on in its place.
    func signedInAgain() async {
        guard let current = info, current.onServer == true else { return }
        if let now = Account.shared.userID, now != current.me {
            await Account.shared.signOut()
            notice = Notice(title: String(localized: "This is another account"),
                            message: String(localized: "This phone joined the party with a different account. Sign in with that one, or leave the party first."))
            return
        }
        await link().refresh()
    }

    /// How many memories this member shared with the party on the server: what
    /// deleting the account would take out of it.
    var sharedByMe: Int {
        guard let current = info, current.onServer == true else { return 0 }
        return memories().filter { $0.isShared && $0.authorID == current.me }.count
    }

    /// Deletes the account on the server with what it shared there: its memories and
    /// comments leave the party, and a party it founded closes. What is on this phone
    /// stays on this phone. True when it worked.
    func deleteAccount() async -> Bool {
        guard let server = Account.shared.server, Account.shared.isSignedIn else { return false }
        do {
            try await server.deleteAccount()
        } catch {
            notice = Notice(title: String(localized: "The account could not be deleted"),
                            message: String(localized: "Check your connection and try again."))
            return false
        }
        Account.shared.lost()
        if info?.onServer == true {
            (transport as? ServerParty)?.forget()
            detach()
        }
        return true
    }

    // MARK: The founder's tools, in a party on the server

    var canManage: Bool { info?.onServer == true && info?.isOwner == true }

    /// The party gets a new link; the old one and its code let nobody in any more.
    func renewInvitation() async {
        guard canManage, let current = info, let server = Account.shared.server else { return }
        do {
            let invite = try await server.renewInvite(of: current.zoneName)
            guard var renewed = info, renewed.zoneName == current.zoneName else { return }
            renewed.inviteURL = ServerParty.link(invite: invite)
            info = renewed
            notice = Notice(title: String(localized: "The link is renewed"),
                            message: String(localized: "The old link and code no longer let anyone in. Send the new one."))
        } catch {
            notice = Notice(title: String(localized: "The link could not be renewed"),
                            message: String(localized: "Check your connection and try again."))
        }
    }

    /// Takes a member out of the party. Their player stays on the roster as a guest,
    /// and the link is renewed: the one they hold would let them straight back in.
    func remove(member player: Player) async {
        guard canManage, let current = info, let member = player.ownerID, member != current.me,
              let server = Account.shared.server else { return }
        let name = player.name
        do {
            try await server.removeMember(member, from: current.zoneName)
            let invite = try? await server.renewInvite(of: current.zoneName)
            if let invite, var renewed = info, renewed.zoneName == current.zoneName {
                renewed.inviteURL = ServerParty.link(invite: invite)
                info = renewed
            }
            await link().refresh()
            notice = Notice(title: String(localized: "\(name) is out of the party"),
                            message: invite == nil ? String(localized: "Renew the invitation link too: the old one would let them back in.")
                                : String(localized: "The invitation link was renewed, so the old one lets nobody in. Send the new one to the others."))
        } catch {
            notice = Notice(title: String(localized: "The member could not be removed"),
                            message: String(localized: "Check your connection and try again."))
        }
    }

    /// Fetches and sends now: when the app comes to the front.
    func refresh() async {
        guard info != nil else { return }
        await link().refresh()
    }

    // MARK: After a change on this phone

    /// A memory was added or edited. `share` is what the form's switch said.
    func saved(_ memory: GameMemory, share: Bool) {
        // Its names were just written: the ids beside them are today's roster's.
        if memory.seat(at: Seating(roster: players()), afresh: true) { save() }
        guard let current = info else { return }
        let key = PartyKey(.memory, memory.stableID)
        if share {
            if !memory.isShared {
                memory.shared = true
                memory.authorID = current.me
                memory.authorName = myPlayer?.name
            }
            let now = Date()
            memory.modifiedAt = now
            // Everyone at its table belongs on the party's roster.
            let seated = Set(memory.table)
            let newcomers = players().filter { !$0.isShared && seated.contains($0.name) }
            for player in newcomers {
                player.shared = true
                player.modifiedAt = now
            }
            save()
            link().send(saves: newcomers.map { PartyKey(.player, $0.stableID) } + [key], deletes: [])
        } else if memory.isShared {
            memory.shared = false
            memory.cloudMeta = nil
            save()
            link().send(saves: [], deletes: [key])
        }
    }

    /// Call before a memory is deleted. Its comments go with it.
    func deleting(_ memory: GameMemory) {
        let id = memory.stableID
        for comment in comments() where comment.memoryID == id { context.delete(comment) }
        guard inParty, memory.isShared else { return }
        link().send(saves: [], deletes: [PartyKey(.memory, id)])
    }

    /// A player was added or edited. In a party, new players join its roster.
    func saved(_ player: Player, isNew: Bool) {
        guard inParty else { return }
        if isNew { player.shared = true }
        guard player.isShared else { return }
        player.modifiedAt = Date()
        save()
        link().send(saves: [PartyKey(.player, player.stableID)], deletes: [])
    }

    /// A new name reached these memories.
    func renamed(in memories: [GameMemory]) {
        guard inParty else { return }
        let shared = memories.filter(\.isShared)
        guard !shared.isEmpty else { return }
        let now = Date()
        for memory in shared { memory.modifiedAt = now }
        save()
        link().send(saves: shared.map { PartyKey(.memory, $0.stableID) }, deletes: [])
    }

    /// Call before a player is deleted.
    func deleting(_ player: Player) {
        guard inParty, player.isShared else { return }
        link().send(saves: [], deletes: [PartyKey(.player, player.stableID)])
    }

    func comment(_ typed: String, on memory: GameMemory) {
        guard let current = info, memory.isShared, let text = PartyRules.tidyComment(typed) else { return }
        let comment = MemoryComment(memoryID: memory.stableID, authorID: current.me, authorName: myPlayer?.name ?? "", text: text)
        context.insert(comment)
        save()
        link().send(saves: [PartyKey(.comment, comment.uuid)], deletes: [])
    }

    func delete(_ comment: MemoryComment) {
        guard canDelete(comment) else { return }
        let key = PartyKey(.comment, comment.uuid)
        context.delete(comment)
        save()
        link().send(saves: [], deletes: [key])
    }

    // MARK: PartyTransportDelegate

    func partyItem(for key: PartyKey) -> PartyItem? {
        switch key.kind {
        case .memory:
            guard let memory = memories().first(where: { $0.uuid == key.id }), memory.isShared else { return nil }
            return .memory(.init(id: key.id, date: memory.date, winner: memory.winner, players: memory.players,
                                 title: memory.title, note: memory.note, photo: memory.photo, board: memory.boardData,
                                 createdAt: memory.createdAt, authorID: memory.authorID, authorName: memory.authorName,
                                 modifiedAt: memory.modifiedAt, meta: memory.cloudMeta,
                                 game: memory.game, scores: memory.scoreData,
                                 playerIDs: memory.playerIDs, winnerID: memory.winnerID))
        case .player:
            guard let player = players().first(where: { $0.uuid == key.id }), player.isShared else { return nil }
            return .player(.init(id: key.id, name: player.name, photo: player.photo, createdAt: player.createdAt,
                                 ownerID: player.ownerID, modifiedAt: player.modifiedAt, meta: player.cloudMeta))
        case .comment:
            guard let comment = comments().first(where: { $0.uuid == key.id }) else { return nil }
            return .comment(.init(id: key.id, memoryID: comment.memoryID, authorID: comment.authorID, authorName: comment.authorName,
                                  text: comment.text, createdAt: comment.createdAt, meta: comment.cloudMeta))
        }
    }

    func partyReceived(_ items: [PartyItem], deleted: [PartyKey]) {
        // Players first: a memory's names should find their faces.
        for case .player(let player) in items { take(player) }
        for case .memory(let memory) in items { take(memory) }
        for case .comment(let comment) in items { take(comment) }
        for key in deleted { remove(key) }
        // The party tells its tables by name: the ids are found here, on this roster.
        seatEveryone()
        save()
        // A profile that was taken away (two phones claimed one player) is asked for again.
        if var current = info, let mine = current.myPlayerID, !players().contains(where: { $0.uuid == mine && $0.ownerID == current.me }) {
            current.myPlayerID = players().first { $0.isShared && $0.ownerID == current.me }?.stableID
            info = current
        }
    }

    func partyStored(_ key: PartyKey, meta: Data?) {
        switch key.kind {
        case .memory: memories().first { $0.uuid == key.id }?.cloudMeta = meta
        case .player: players().first { $0.uuid == key.id }?.cloudMeta = meta
        case .comment: comments().first { $0.uuid == key.id }?.cloudMeta = meta
        }
        save()
    }

    func partyConflict(with item: PartyItem) -> Bool {
        let mine: Date?
        let theirs: Date?
        switch item {
        case .memory(let memory):
            mine = memories().first { $0.uuid == memory.id }?.modifiedAt
            theirs = memory.modifiedAt
        case .player(let player):
            mine = players().first { $0.uuid == player.id }?.modifiedAt
            theirs = player.modifiedAt
        case .comment:
            // Comments are written once.
            mine = nil
            theirs = nil
        }
        if PartyRules.localWins(localChanged: mine, partyChanged: theirs) {
            // This phone's version goes again, on top of theirs.
            partyStored(item.key, meta: item.meta)
            return true
        }
        partyReceived([item], deleted: [])
        return false
    }

    func partyEnded() {
        guard info != nil else { return }
        detach()
        joining = nil
        notice = Notice(title: String(localized: "The party has ended"),
                        message: String(localized: "Its memories and players stay on this phone."))
    }

    func partyActivity(busy: Bool, pending: Int) {
        if self.busy != busy { self.busy = busy }
        if self.pending != pending { self.pending = pending }
    }

    // MARK: Taking in the party's changes

    private func take(_ item: PartyItem.Player) {
        let roster = players()
        let all = memories()
        let incoming = PartyRules.Entry(id: item.id, name: item.name, owner: item.ownerID, createdAt: item.createdAt, shared: true)

        func fill(_ player: Player, keepPhoto: Bool = false) {
            if player.name != item.name { player.rename(to: item.name, in: all) }
            player.uuid = item.id
            player.shared = true
            player.ownerID = item.ownerID
            player.createdAt = item.createdAt
            player.modifiedAt = item.modifiedAt
            player.cloudMeta = item.meta
            if !keepPhoto, player.photo != item.photo { player.photo = item.photo }
        }

        switch PartyRules.landing(of: incoming, on: roster.map(\.entry)) {
        case .update(let id):
            guard let player = roster.first(where: { $0.uuid == id }) else { return }
            if keepsOwn(PartyKey(.player, id), changed: player.modifiedAt, theirs: item.modifiedAt) {
                player.cloudMeta = item.meta
            } else {
                fill(player)
            }

        case .adopt(let id):
            guard let player = roster.first(where: { $0.uuid == id }) else { return }
            // A photo taken on this phone is given to the party when it has none.
            let gift = item.photo == nil && player.photo != nil
            fill(player, keepPhoto: gift)
            if gift {
                player.modifiedAt = Date()
                link().send(saves: [PartyKey(.player, item.id)], deletes: [])
            }

        case .duplicate(let other):
            // Two phones added a player with one name at the same time. One stays, the
            // same one on every phone.
            guard let player = roster.first(where: { $0.uuid == other }) else { return }
            if PartyRules.survivor(player.entry, incoming).id == item.id {
                link().send(saves: [], deletes: [PartyKey(.player, other)])
                fill(player)
            } else {
                link().send(saves: [], deletes: [PartyKey(.player, item.id)])
            }

        case .insert:
            let player = Player(name: item.name, createdAt: item.createdAt, photo: item.photo)
            context.insert(player)
            fill(player)
        }
    }

    private func take(_ item: PartyItem.Memory) {
        let memory: GameMemory
        if let known = memories().first(where: { $0.uuid == item.id }) {
            if keepsOwn(PartyKey(.memory, item.id), changed: known.modifiedAt, theirs: item.modifiedAt) {
                known.cloudMeta = item.meta
                return
            }
            memory = known
        } else {
            memory = GameMemory(date: item.date, winner: item.winner)
            memory.uuid = item.id
            context.insert(memory)
        }
        if item.playerIDs != nil || item.winnerID != nil {
            // A party on the server tells its tables by id: the same on every phone.
            memory.playerIDs = item.playerIDs
            memory.winnerID = item.winnerID
        } else if memory.winner != item.winner || memory.players != item.players {
            // Other names: the ids that stood beside the old ones say nothing about them.
            memory.playerIDs = nil
            memory.winnerID = nil
        }
        memory.date = item.date
        memory.winner = item.winner
        memory.players = item.players
        memory.title = item.title
        memory.note = item.note
        if memory.photo != item.photo { memory.photo = item.photo }
        memory.boardData = item.board
        memory.game = item.game
        memory.scoreData = item.scores
        memory.createdAt = item.createdAt
        memory.authorID = item.authorID
        memory.authorName = item.authorName
        memory.modifiedAt = item.modifiedAt
        memory.cloudMeta = item.meta
        memory.shared = true
    }

    private func take(_ item: PartyItem.Comment) {
        if let known = comments().first(where: { $0.uuid == item.id }) {
            known.text = item.text
            known.authorName = item.authorName
            known.cloudMeta = item.meta
        } else {
            let comment = MemoryComment(uuid: item.id, memoryID: item.memoryID, authorID: item.authorID,
                                        authorName: item.authorName, text: item.text, createdAt: item.createdAt)
            comment.cloudMeta = item.meta
            context.insert(comment)
        }
    }

    /// A change made here that is still on its way out is not undone by an older
    /// version arriving from the party: it goes out on top of that version instead.
    private func keepsOwn(_ key: PartyKey, changed: Date?, theirs: Date?) -> Bool {
        link().hasUnsent(key) && PartyRules.localWins(localChanged: changed, partyChanged: theirs)
    }

    private func remove(_ key: PartyKey) {
        switch key.kind {
        case .memory:
            guard let memory = memories().first(where: { $0.uuid == key.id }), memory.isShared else { return }
            for comment in comments() where comment.memoryID == key.id { context.delete(comment) }
            context.delete(memory)
        case .player:
            if let player = players().first(where: { $0.uuid == key.id }), player.isShared { context.delete(player) }
        case .comment:
            if let comment = comments().first(where: { $0.uuid == key.id }) { context.delete(comment) }
        }
    }

    // MARK: Plumbing

    /// The member's player: the one they picked, or a new one with the name they typed.
    private func player(for profile: Profile, me: String) -> Player {
        let mine: Player
        switch profile {
        case .player(let player):
            mine = player
        case .new(let typed):
            let name = Player.tidy(typed)
            if let namesake = players().first(where: { Player.same($0.name, name) }) {
                mine = namesake
            } else {
                mine = Player(name: name)
                context.insert(mine)
            }
        }
        mine.ownerID = me
        mine.shared = true
        mine.modifiedAt = Date()
        return mine
    }

    /// What the party shared becomes this phone's own.
    private func detach() {
        for player in players() where player.isShared || player.ownerID != nil {
            player.shared = false
            player.ownerID = nil
            player.cloudMeta = nil
        }
        for memory in memories() where memory.isShared {
            memory.shared = false
            memory.cloudMeta = nil
        }
        for comment in comments() { comment.cloudMeta = nil }
        save()
        hidden = []
        info = nil
        drop()
    }

    private func drop() {
        guard info == nil else { return }
        transport = nil
        monitor?.cancel()
        monitor = nil
        busy = false
        pending = 0
        online = true
    }

    /// The storage of the party this phone is in. Outside a party it is the one a new
    /// party would get: the app's server where there is one, iCloud otherwise, or the
    /// kind `wanted` by an invitation.
    private func link(onServer wanted: Bool? = nil) -> PartyTransport {
        if let transport, info != nil || wanted == nil || wanted == transportOnServer { return transport }
        var made: PartyTransport?
        #if DEBUG
        // The tests' party lives in memory: no account, no network.
        if ProcessInfo.processInfo.environment["PARTY_TEST"] != nil { made = FakeParty() }
        #endif
        transportOnServer = false
        if made == nil, info?.onServer ?? wanted ?? true, let server = Account.shared.server {
            made = ServerParty(server: server)
            transportOnServer = true
        }
        let chosen = made ?? CloudParty()
        chosen.delegate = self
        transport = chosen
        return chosen
    }

    /// Whether there is a connection, so the party's card can say why changes wait.
    private func watchConnection() {
        guard monitor == nil else { return }
        #if DEBUG
        // The tests' party needs no network, and should not care whether there is one.
        if ProcessInfo.processInfo.environment["PARTY_TEST"] != nil { return }
        #endif
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                guard let self, self.online != online else { return }
                self.online = online
                if online { await self.refresh() }
            }
        }
        monitor.start(queue: .global(qos: .utility))
        self.monitor = monitor
    }

    private func persist() {
        if let info, let data = try? JSONEncoder().encode(info) {
            defaults.set(data, forKey: PartyStore.key)
        } else {
            defaults.removeObject(forKey: PartyStore.key)
        }
    }

    private func save() {
        try? context.save()
    }

    /// Players and memories from before parties get the id a party knows them by.
    private func giveLastingIDs() {
        var changed = false
        for player in players() where player.uuid == nil {
            player.uuid = UUID().uuidString
            changed = true
        }
        for memory in memories() where memory.uuid == nil {
            memory.uuid = UUID().uuidString
            changed = true
        }
        if changed { try? context.save() }
    }

    /// Every memory gets the ids of today's roster beside its names: those from before
    /// ids were kept, those the party just sent, and those whose player took a new id
    /// when the party's player and the phone's own became one. True when any changed.
    @discardableResult
    private func seatEveryone() -> Bool {
        let seating = Seating(roster: players())
        var changed = false
        for memory in memories() where memory.seat(at: seating) { changed = true }
        return changed
    }

    private func players() -> [Player] {
        (try? context.fetch(FetchDescriptor<Player>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    private func memories() -> [GameMemory] {
        (try? context.fetch(FetchDescriptor<GameMemory>())) ?? []
    }

    private func comments() -> [MemoryComment] {
        (try? context.fetch(FetchDescriptor<MemoryComment>())) ?? []
    }
}
