import SwiftUI
import SwiftData
import BoardCore

// MARK: The card on the players tab

/// The party, at the top of the players tab: an offer to start one, or who is in it,
/// how its copy compares with this phone's, and the way to invite and to leave.
struct PartyCard: View {
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var showSetup = false
    @State private var askLeave = false
    @State private var leaving = false

    /// Where the app is found, for friends who do not have it yet.
    private static let storePage = "https://apps.apple.com/app/id6850456974"

    var body: some View {
        Group {
            if let info = party.info {
                joined(info)
            } else {
                offer
            }
        }
        .sheet(isPresented: $showSetup) {
            PartySetupSheet()
        }
    }

    private var offer: some View {
        Button {
            showSetup = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 46, height: 46)
                    .background(Theme.well, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start a party")
                        .font(.display(17))
                    Text("Share memories with your group and comment on them.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.muted)
            }
            .foregroundStyle(Theme.text)
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.vertical, 12)
            .card(radius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func joined(_ info: PartyInfo) -> some View {
        // Members are the players that are somebody's profile; this phone's first.
        let members = players.filter { $0.isShared && $0.ownerID != nil }
            .sorted { party.isMe($0) && !party.isMe($1) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Party")
                        .font(.display(19))
                    Text("\(members.count) members · \(party.status)")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                Menu {
                    if !party.hidden.isEmpty {
                        Button {
                            party.showAll()
                        } label: {
                            Label("Show hidden members", systemImage: "eye")
                        }
                    }
                    Button(role: .destructive) {
                        askLeave = true
                    } label: {
                        Label(info.isOwner ? "Close the party" : "Leave the party", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.soft)
                        .frame(width: 44, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Party options")
            }

            if !members.isEmpty {
                HStack(spacing: -8) {
                    ForEach(members) { member in
                        Avatar(name: member.name, photo: member.photo, size: 38)
                            .overlay(Circle().strokeBorder(Theme.card, lineWidth: 2))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: members.map(\.name).joined(separator: ", ")))
            }

            if info.myPlayerID == nil {
                Button {
                    party.joining = .choosing
                } label: {
                    Label("Choose your profile", systemImage: "person.crop.circle.badge.questionmark")
                }
                .buttonStyle(SmallButtonStyle())
            }

            if let link = info.inviteURL {
                ShareLink(item: invitation(link)) {
                    Label("Invite friends", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(SmallButtonStyle())
            }
        }
        .foregroundStyle(Theme.text)
        .padding(14)
        .card(radius: 18)
        .opacity(leaving ? 0.5 : 1)
        .disabled(leaving)
        .alert(info.isOwner ? "Close the party for everyone?" : "Leave the party?", isPresented: $askLeave) {
            Button(info.isOwner ? "Close the party" : "Leave the party", role: .destructive) {
                leaving = true
                Task {
                    _ = await party.leave()
                    leaving = false
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(info.isOwner
                 ? "Everyone keeps the party's memories on their own phone, but they are no longer shared and nobody can comment."
                 : "The party's memories stay on this phone but stop updating. Your friends keep theirs.")
        }
    }

    /// The words that go out with the link. They carry the store page too: the link
    /// only opens on a phone that has the app.
    private func invitation(_ link: URL) -> String {
        String(localized: "Join our Board Night party. Get the app first: \(PartyCard.storePage) Then open this link: \(link.absoluteString)")
    }
}

// MARK: "Which one are you?"

/// A member's answer while they give it: a face from the list, or a name of their own.
struct ProfileDraft {
    var picked: Player?
    var name = ""

    var profile: PartyStore.Profile? {
        if let picked { return .player(picked) }
        return Player.tidy(name).isEmpty ? nil : .new(name)
    }
}

/// Faces to pick from and a field for a name that is not among them.
struct ProfilePicker: View {
    let candidates: [Player]
    /// Names that are already somebody's profile.
    let taken: [String]
    @Binding var draft: ProfileDraft
    @FocusState private var nameFocused: Bool

    /// The typed name is another member's.
    static func clash(_ draft: ProfileDraft, taken: [String]) -> Bool {
        guard draft.picked == nil else { return false }
        let name = Player.tidy(draft.name)
        return !name.isEmpty && taken.contains { Player.same($0, name) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !candidates.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 12) {
                    ForEach(candidates) { player in
                        let on = draft.picked?.persistentModelID == player.persistentModelID
                        Button {
                            draft.picked = on ? nil : player
                            draft.name = ""
                            nameFocused = false
                        } label: {
                            FaceCell(name: player.name, photo: player.photo, size: 54)
                                .overlay(alignment: .top) {
                                    Circle()
                                        .strokeBorder(on ? Theme.accent : .clear, lineWidth: 3)
                                        .frame(width: 60, height: 60)
                                        .offset(y: 54 * 0.2 - 3)
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("I am \(player.name)")
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 12)
                .card()

                Text("Not on the list?")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 4)
            }

            TextField("", text: $draft.name, prompt: Text("Your name").foregroundColor(Theme.muted))
                .focused($nameFocused)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onChange(of: draft.name) { _, value in
                    if value.count > Player.nameLimit { draft.name = String(value.prefix(Player.nameLimit)) }
                    if !value.isEmpty { draft.picked = nil }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .card()
                .accessibilityLabel("Your name")

            if ProfilePicker.clash(draft, taken: taken) {
                Text("Someone in the party already goes by this name.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.warn)
            }
        }
    }
}

// MARK: Starting a party

struct PartySetupSheet: View {
    @EnvironmentObject private var party: PartyStore
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var draft = ProfileDraft()
    @State private var availability: PartyAvailability?
    @State private var working = false

    private var canStart: Bool {
        availability == .ready && draft.profile != nil && !working
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Start a party")
                    .font(.display(18))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Button("Cancel") { dismiss() }
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                        .disabled(working)
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        PartyPoint(symbol: "link", text: String(localized: "You send your friends a link. They join with it."))
                        PartyPoint(symbol: "crown.fill", text: String(localized: "Memories recorded from now on are shared with the party. Earlier ones stay only on this phone."))
                        PartyPoint(symbol: "bubble.left.fill", text: String(localized: "Everyone in the party can comment on a shared memory."))
                        PartyPoint(symbol: "person.2.fill", text: String(localized: "The players on this phone, with their photos, become the party's roster."))
                        PartyPoint(symbol: "hand.raised.fill", text: PartyPoint.conduct)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Which one are you?").sectionLabel()
                        ProfilePicker(candidates: players, taken: [], draft: $draft)
                    }

                    if let availability, availability != .ready {
                        Label(PartySetupSheet.reason(availability), systemImage: "exclamationmark.icloud")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.warn)
                    }

                    VStack(spacing: 8) {
                        Button(action: start) {
                            if working {
                                ProgressView().tint(Theme.onAccent)
                            } else {
                                Label("Start the party", systemImage: "person.3.fill")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!canStart)
                        Text("The party is kept in iCloud, in your own account. Nobody outside the party can read it.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                    }
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.bg.ignoresSafeArea())
        .interactiveDismissDisabled(working)
        .task {
            availability = await party.availability()
        }
    }

    static func reason(_ availability: PartyAvailability) -> String {
        switch availability {
        case .noAccount: return String(localized: "Sign in to iCloud in Settings to start a party.")
        case .restricted: return String(localized: "iCloud is switched off for this phone, so a party cannot be started.")
        default: return String(localized: "iCloud cannot be reached right now. Check your connection.")
        }
    }

    private func start() {
        guard let profile = draft.profile, canStart else { return }
        working = true
        Task {
            let started = await party.create(as: profile)
            working = false
            if started { dismiss() }
        }
    }
}

private struct PartyPoint: View {
    let symbol: String
    let text: String

    /// What everyone agrees to by being in a party, and what they can do about a
    /// member who does not keep to it.
    static var conduct: String {
        String(localized: "Share nothing offensive. Anyone can report a comment or a memory, or hide a member.")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(Theme.accent)
                .frame(width: 22)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.soft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Joining a party

/// What a newcomer sees after opening a friend's link: a moment of waiting, then
/// "Which one are you?".
struct PartyJoinSheet: View {
    @EnvironmentObject private var party: PartyStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var draft = ProfileDraft()

    var body: some View {
        Group {
            if party.joining == .working {
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Joining the party…")
                        .font(.display(20))
                        .foregroundStyle(Theme.text)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                choosing
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .interactiveDismissDisabled(party.joining == .working)
    }

    private var choosing: some View {
        // The party's players that are nobody's profile yet; the rest are taken.
        let free = players.filter { $0.isShared && $0.ownerID == nil }
        let taken = players.filter { $0.isShared && $0.ownerID != nil }.map(\.name)
        let ready = draft.profile != nil && !ProfilePicker.clash(draft, taken: taken)
        return VStack(spacing: 0) {
            ZStack {
                Text("You are in the party")
                    .font(.display(18))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Button("Later") { party.joining = nil }
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        PartyPoint(symbol: "crown.fill", text: String(localized: "Memories recorded from now on are shared with the party. Your earlier ones stay only on this phone."))
                        PartyPoint(symbol: "hand.raised.fill", text: PartyPoint.conduct)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Which one are you?").sectionLabel()
                        ProfilePicker(candidates: free, taken: taken, draft: $draft)
                    }

                    VStack(spacing: 8) {
                        Button {
                            if let profile = draft.profile { party.claim(profile) }
                        } label: {
                            Label("This is me", systemImage: "person.fill.checkmark")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!ready)
                        Text("Your comments carry this name and photo.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

// MARK: On a memory

/// Whether a memory is the party's or this phone's own: a small mark on its picture.
/// Shown only in a party; outside one every memory is the phone's own.
struct ShareMark: View {
    let shared: Bool
    var comments = 0

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: shared ? "person.2.fill" : "lock.fill")
                .font(.system(size: 10, weight: .semibold))
            if comments > 0 {
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: 10))
                    .padding(.leading, 2)
                Text(verbatim: "\(comments)")
                    .font(.system(size: 12, weight: .bold))
            }
        }
        .foregroundStyle(Theme.soft)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(Theme.card.opacity(0.92), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: MemoryMark(shared: shared, comments: comments).spoken))
    }
}

extension GameMemory {
    /// Who added a shared memory, by the name they go by now.
    func author(among players: [Player]) -> String? {
        if let authorID, let profile = players.first(where: { $0.ownerID == authorID }) { return profile.name }
        return authorName
    }
}

/// The comments under a shared memory.
struct CommentsSection: View {
    let memory: GameMemory
    let comments: [MemoryComment]
    let players: [Player]
    /// Where a report or a hiding waits to be confirmed.
    @Binding var moderation: Moderation?

    @EnvironmentObject private var party: PartyStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Comments").sectionLabel()
            if comments.isEmpty {
                Text("No comments yet. Write the first one.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .card()
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(comments) { comment in
                        row(comment)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
        }
    }

    private func row(_ comment: MemoryComment) -> some View {
        // The writer as they are now; after the party, as they were.
        let profile = players.first { $0.ownerID != nil && $0.ownerID == comment.authorID } ?? players.first { $0.name == comment.authorName }
        let name = profile?.name ?? comment.authorName
        return HStack(alignment: .top, spacing: 10) {
            Avatar(name: name.isEmpty ? "?" : name, photo: profile?.photo, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(name)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                    Text(comment.createdAt.formatted(.relative(presentation: .named)))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Text(comment.text)
                    .font(.system(size: 15))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            // One's own comment can be taken back; another member's can be reported,
            // and its writer hidden. After the party there is nothing to do to either.
            if party.canDelete(comment) || party.canHide(comment.authorID) {
                Menu {
                    if party.canDelete(comment) {
                        Button(role: .destructive) {
                            party.delete(comment)
                        } label: {
                            Label("Delete comment", systemImage: "trash")
                        }
                    } else {
                        Button {
                            moderation = .report(PartyReport(kind: .comment, member: comment.authorID, name: name,
                                                             date: comment.createdAt, text: comment.text))
                        } label: {
                            Label("Report comment", systemImage: "exclamationmark.bubble")
                        }
                        if let author = comment.authorID {
                            Button {
                                moderation = .hide(member: author, name: name)
                            } label: {
                                Label("Hide this member", systemImage: "eye.slash")
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 36, height: 30)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Comment options")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The two questions before a member acts on another member's words: "Report this?"
/// and "Hide them?".
struct ModerationAlerts: ViewModifier {
    @Binding var pending: Moderation?
    @EnvironmentObject private var party: PartyStore

    private var report: PartyReport? {
        if case .report(let report)? = pending { return report }
        return nil
    }

    private var hiding: (member: String, name: String)? {
        if case .hide(let member, let name)? = pending { return (member, name) }
        return nil
    }

    private func shown(_ on: Bool) -> Binding<Bool> {
        Binding(get: { on }, set: { if !$0 { pending = nil } })
    }

    func body(content: Content) -> some View {
        let hideTitle: LocalizedStringKey = (hiding?.name ?? "").isEmpty ? "Hide this member?" : "Hide \(hiding?.name ?? "")?"
        return content
            .alert(report?.kind == .memory ? "Report this memory?" : "Report this comment?", isPresented: shown(report != nil), presenting: report) { report in
                Button("Report") { party.report(report, hiding: false) }
                if party.canHide(report.member) {
                    Button("Report and hide this member") { party.report(report, hiding: true) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The report opens as an e-mail to the developer for you to send. It holds the text, who wrote it and when. Photos are not included.")
            }
            .alert(hideTitle, isPresented: shown(hiding != nil), presenting: hiding) { hiding in
                Button("Hide") { party.hide(hiding.member) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Their comments and the memories they added disappear from this phone. Nothing changes for the others. You can bring them back from the party's options.")
            }
    }
}

/// Where a comment is written: it stays above the keyboard at the foot of the memory.
struct CommentBar: View {
    let memory: GameMemory
    var onSent: () -> Void = {}

    @EnvironmentObject private var party: PartyStore
    @State private var text = ""
    @FocusState private var focused: Bool

    private var ready: Bool { PartyRules.tidyComment(text) != nil }

    var body: some View {
        Group {
            if party.info?.myPlayerID == nil {
                Button {
                    party.joining = .choosing
                } label: {
                    Label("Choose your profile to comment", systemImage: "person.crop.circle.badge.questionmark")
                }
                .buttonStyle(SmallButtonStyle())
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("", text: $text, prompt: Text("Write a comment…").foregroundColor(Theme.muted), axis: .vertical)
                        .focused($focused)
                        .lineLimit(1...4)
                        .onChange(of: text) { _, value in
                            if value.count > PartyRules.commentLimit { text = String(value.prefix(PartyRules.commentLimit)) }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
                        .accessibilityLabel("Write a comment")
                    Button {
                        party.comment(text, on: memory)
                        text = ""
                        focused = false
                        onSent()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 42, height: 42)
                            .background(Theme.accent, in: Circle())
                    }
                    .opacity(ready ? 1 : 0.4)
                    .disabled(!ready)
                    .accessibilityLabel("Send comment")
                }
            }
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Theme.bg)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}
