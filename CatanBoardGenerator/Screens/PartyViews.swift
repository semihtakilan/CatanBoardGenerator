import AuthenticationServices
import CoreImage.CIFilterBuiltins
import SwiftUI
import SwiftData
import BoardCore

// MARK: The card on the players tab

/// The party, at the top of the players tab: an offer to start one, or who is in it,
/// how its copy compares with this phone's, and the way to invite and to leave.
struct PartyCard: View {
    @EnvironmentObject private var party: PartyStore
    @ObservedObject private var account = Account.shared
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var showSetup = false
    @State private var askLeave = false
    @State private var leaving = false
    @State private var showCode = false
    @State private var showSignIn = false
    @State private var askRemove = false
    @State private var showAccount = false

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
                PrintDisc(icon: .group, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start a party")
                        .display(17)
                    Text("Share memories with your group and comment on them.")
                        .type(13)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                PrintIcon(.forward, size: 15)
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
                        .display(19)
                    Text("\(members.count) members · \(party.status)")
                        .type(13)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                Menu {
                    if !party.hidden.isEmpty {
                        Button {
                            party.showAll()
                        } label: {
                            MenuLabel("Show hidden members", icon: .eye)
                        }
                    }
                    if party.canManage {
                        Button {
                            Task { await party.renewInvitation() }
                        } label: {
                            MenuLabel("Renew the invitation link", icon: .shuffle)
                        }
                        if members.contains(where: { !party.isMe($0) }) {
                            Button {
                                askRemove = true
                            } label: {
                                MenuLabel("Remove a member", icon: .people)
                            }
                        }
                    }
                    if info.onServer == true, account.isSignedIn {
                        Button {
                            showAccount = true
                        } label: {
                            MenuLabel("Your account", icon: .me)
                        }
                    }
                    Button(role: .destructive) {
                        askLeave = true
                    } label: {
                        MenuLabel(info.isOwner ? "Close the party" : "Leave the party", icon: .leave)
                    }
                } label: {
                    PrintIcon(.dots, size: 22)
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
                    PrintLabel("Choose your profile", icon: .me)
                }
                .buttonStyle(SmallButtonStyle())
            }

            if info.onServer == true, !account.isSignedIn {
                // The server no longer knows this phone: changes wait until it does.
                Button {
                    showSignIn = true
                } label: {
                    PrintLabel("Sign in again", icon: .me)
                }
                .buttonStyle(SmallButtonStyle(strong: true))
            }

            if let link = info.inviteURL {
                ShareLink(item: invitation(link)) {
                    PrintLabel("Invite friends", icon: .share)
                }
                .buttonStyle(SmallButtonStyle())
                if info.onServer == true {
                    // Friends at the same table point a camera at it.
                    Button {
                        showCode = true
                    } label: {
                        PrintLabel("Show the code", icon: .grid)
                    }
                    .buttonStyle(SmallButtonStyle())
                    .sheet(isPresented: $showCode) {
                        InviteCodeSheet(link: link)
                    }
                }
            }
        }
        .foregroundStyle(Theme.text)
        .padding(14)
        .card(radius: 18)
        .opacity(leaving ? 0.5 : 1)
        .disabled(leaving)
        .confirmationDialog("Remove a member", isPresented: $askRemove, titleVisibility: .visible) {
            ForEach(members.filter { !party.isMe($0) }) { member in
                Button(member.name, role: .destructive) {
                    Task { await party.remove(member: member) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They keep what the party shared so far on their phone, and their player stays on the roster as a guest.")
        }
        .sheet(isPresented: $showSignIn) {
            SignInSheet(title: "Sign in again", words: "Your changes wait on this phone until you sign in.") {
                showSignIn = false
                Task { await party.signedInAgain() }
            }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet()
        }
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
        String(localized: "Join our Tablefolk party. Get the app first: \(PartyCard.storePage) Then open this link: \(link.absoluteString)")
    }
}

// MARK: Signing in

/// Apple's own button and, where the app has one, Google's. `done` is called once
/// somebody is signed in.
struct SignInButtons: View {
    @ObservedObject private var account = Account.shared
    @Environment(\.colorScheme) private var scheme
    let done: () -> Void
    @State private var working = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 10) {
            SignInWithAppleButton(.continue) { request in
                account.prepare(request)
            } onCompletion: { result in
                run { try await account.finish(result) }
            }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .frame(height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if account.offersGoogle {
                Button {
                    run { try await account.signInWithGoogle() }
                } label: {
                    Text("Continue with Google")
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            if working {
                ProgressView()
            } else if failed {
                Text("Could not sign in. Check your connection and try again.")
                    .type(13, .medium)
                    .foregroundStyle(Theme.warn)
                    .multilineTextAlignment(.center)
            }
        }
        .disabled(working)
    }

    private func run(_ signIn: @escaping () async throws -> Void) {
        working = true
        failed = false
        Task {
            do {
                try await signIn()
                working = false
                done()
            } catch is Account.Cancelled {
                working = false
            } catch {
                working = false
                failed = true
            }
        }
    }
}

/// A page with nothing on it but why to sign in, and the buttons.
struct SignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let words: LocalizedStringKey
    let done: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .sheetTitle()
                HStack {
                    Button("Later") { dismiss() }
                        .type(17)
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                    Spacer()
                }
            }
                .onPicture()
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            VStack(spacing: 18) {
                Text(words)
                    .type(15)
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                SignInButtons(done: done)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            Spacer(minLength: 0)
        }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium])
    }
}

/// Signing out, and deleting the account with what it shared.
struct AccountSheet: View {
    @EnvironmentObject private var party: PartyStore
    @Environment(\.dismiss) private var dismiss
    @State private var askDelete = false
    @State private var working = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Your account")
                    .sheetTitle()
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .type(17, .semibold)
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                }
            }
                .onPicture()
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            VStack(spacing: 14) {
                Text(party.inParty ? "The account is how the party knows this phone. Signed out, your changes wait here until you sign in again."
                     : "The account is how a party knows this phone. It holds the name and photo you show there, nothing else.")
                    .type(15)
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Sign out") {
                    working = true
                    Task {
                        await Account.shared.signOut()
                        dismiss()
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
                Button("Delete account") { askDelete = true }
                    .buttonStyle(WarnButtonStyle())
                if working { ProgressView() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .disabled(working)
            Spacer(minLength: 0)
        }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium])
        .confirmationDialog("Delete your account?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                working = true
                Task {
                    let gone = await party.deleteAccount()
                    working = false
                    if gone { dismiss() }
                }
            }
            if party.info?.onServer == true, party.info?.isOwner == false {
                // Leaving keeps what was shared where the friends can see it.
                Button("Leave the party") {
                    working = true
                    Task {
                        let left = await party.leave()
                        working = false
                        if left { dismiss() }
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if party.info?.onServer == true {
                Text("Memories you shared with the party: \(party.sharedByMe). They and your comments leave it, and a party you started closes for everyone. Leaving the party instead keeps them there. What is on this phone stays. This cannot be undone.")
            } else {
                Text("The memories and comments you shared leave the party, and a party you started closes for everyone. What is on this phone stays. This cannot be undone.")
            }
        }
    }
}

/// The invitation as a code a camera reads.
struct InviteCodeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let link: URL

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Scan to join")
                    .sheetTitle()
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .type(17, .semibold)
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                }
            }
                .onPicture()
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            VStack(spacing: 16) {
                if let code = InviteCodeSheet.code(for: link) {
                    Image(uiImage: code)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 260)
                        .padding(14)
                        // A camera reads dark on white, whatever the phone's appearance.
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("Invitation code")
                }
                Text("A friend points their camera at this and opens the link. Whoever has it can join, so show it only to the people you want in.")
                    .type(14)
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            Spacer(minLength: 0)
        }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    static func code(for link: URL) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(link.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let squares = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let image = CIContext().createCGImage(squares, from: squares.extent) else { return nil }
        return UIImage(cgImage: image)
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
    @Environment(\.dynamicTypeSize) private var typeSize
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
                LazyVGrid(columns: .faces(typeSize), spacing: 12) {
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
                    .type(13)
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
                    .type(13)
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
    @State private var showAccount = false

    private var canStart: Bool {
        availability == .ready && draft.profile != nil && !working
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Start a party")
                    .sheetTitle()
                HStack {
                    Button("Cancel") { dismiss() }
                        .type(17)
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                        .disabled(working)
                    Spacer()
                }
            }
                .onPicture()
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        PartyPoint(symbol: .share, text: String(localized: "You send your friends a link. They join with it."))
                        PartyPoint(symbol: .crown, text: String(localized: "Memories recorded from now on are shared with the party. Earlier ones stay only on this phone."))
                        PartyPoint(symbol: .talk, text: String(localized: "Everyone in the party can comment on a shared memory."))
                        PartyPoint(symbol: .people, text: String(localized: "The players on this phone, with their photos, become the party's roster."))
                        PartyPoint(symbol: .flag, text: PartyPoint.conduct)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Which one are you?").sectionLabel()
                        ProfilePicker(candidates: players, taken: [], draft: $draft)
                    }

                    if party.usesServer, availability == .noAccount {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Your account").sectionLabel()
                            Text("A party knows its members by their accounts. Sign in to start one; players without the app stay on the roster as guests.")
                                .type(14)
                                .foregroundStyle(Theme.soft)
                                .fixedSize(horizontal: false, vertical: true)
                            SignInButtons {
                                Task { availability = await party.availability() }
                            }
                        }
                    } else if party.usesServer, availability == .ready {
                        HStack(spacing: 6) {
                            Text("You are signed in.")
                                .foregroundStyle(Theme.muted)
                            Button("Your account") { showAccount = true }
                                .foregroundStyle(Theme.accent)
                        }
                        .type(14, .medium)
                        .sheet(isPresented: $showAccount, onDismiss: {
                            Task { availability = await party.availability() }
                        }) {
                            AccountSheet()
                        }
                    } else if let availability, availability != .ready {
                        HStack(spacing: 8) {
                            PrintIcon(.cloudAlert, size: 22)
                            Text(PartySetupSheet.reason(availability))
                        }
                            .type(14, .medium)
                            .foregroundStyle(Theme.warn)
                    }

                    VStack(spacing: 8) {
                        Button(action: start) {
                            if working {
                                ProgressView().tint(Theme.onAccent)
                            } else {
                                PrintLabel("Start the party", icon: .group)
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!canStart)
                        Text(party.usesServer ? "The party is kept on the app's server, so friends on any phone can join."
                             : "The party is kept in iCloud, in your own account. Nobody outside the party can read it.")
                            .type(13)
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
    let symbol: PrintIcon.Name
    let text: String

    /// What everyone agrees to by being in a party, and what they can do about a
    /// member who does not keep to it.
    static var conduct: String {
        String(localized: "Share nothing offensive. Anyone can report a comment or a memory, or hide a member.")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PrintIcon(symbol, size: 18)
                .foregroundStyle(Theme.accent)
                .frame(width: 22)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .type(15)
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
            if party.joining == .signingIn {
                SignInSheet(title: "Join the party", words: "Sign in to join your friends' party. They will see the name and photo you choose next.") {
                    Task { await party.signedIn() }
                }
            } else if party.joining == .working {
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Joining the party…")
                        .display(20)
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
                    .sheetTitle()
                HStack {
                    Button("Later") { party.joining = nil }
                        .type(17)
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                    Spacer()
                }
            }
                .onPicture()
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        PartyPoint(symbol: .crown, text: String(localized: "Memories recorded from now on are shared with the party. Your earlier ones stay only on this phone."))
                        PartyPoint(symbol: .flag, text: PartyPoint.conduct)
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
                            PrintLabel("This is me", icon: .me)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!ready)
                        Text("Your comments carry this name and photo.")
                            .type(13)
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
            PrintIcon(shared ? .people : .lock, size: 13)
            if comments > 0 {
                PrintIcon(.talk, size: 12)
                    .padding(.leading, 2)
                Text(verbatim: "\(comments)")
                    .type(12, .bold)
            }
        }
        .foregroundStyle(Theme.soft)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(PrintPlate(face: Theme.card, radius: 8, line: 1.3, ink: Theme.cardLine, seed: 95))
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
                    .type(14)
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
                        .type(14, .bold)
                        .lineLimit(1)
                    Text(comment.createdAt.formatted(.relative(presentation: .named)))
                        .type(12)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Text(comment.text)
                    .type(15)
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
                            MenuLabel("Delete comment", icon: .bin)
                        }
                    } else {
                        Button {
                            moderation = .report(PartyReport(kind: .comment, member: comment.authorID, name: name,
                                                             date: comment.createdAt, text: comment.text))
                        } label: {
                            MenuLabel("Report comment", icon: .talkAlert)
                        }
                        if let author = comment.authorID {
                            Button {
                                moderation = .hide(member: author, name: name)
                            } label: {
                                MenuLabel("Hide this member", icon: .hidden)
                            }
                        }
                    }
                } label: {
                    PrintIcon(.dots, size: 18)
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
                    PrintLabel("Choose your profile to comment", icon: .me)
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
                        .background(PrintPlate(face: Theme.card, radius: 14, line: 1.6, ink: Theme.cardLine, seed: 97))
                        .accessibilityLabel("Write a comment")
                    Button {
                        party.comment(text, on: memory)
                        text = ""
                        focused = false
                        onSent()
                    } label: {
                        PrintDisc(icon: .up, size: 42)
                    }
                    .buttonStyle(PressStyle())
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
