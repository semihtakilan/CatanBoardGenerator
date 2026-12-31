import AuthenticationServices
import CryptoKit
import Security
import SwiftUI
import BoardCore

/// Where the party's server is. It is read from `Server.plist`, a file kept out of the
/// repository; without it the app has no server and a party stays in iCloud.
///
///     URL             https://<project>.supabase.co
///     Key             the project's publishable key
///     GoogleClientID  the iOS client id of the Google sign-in (optional)
///     Test            false only for the project people use
struct ServerPlace {
    let place: PartyServer.Place
    let googleClientID: String?

    static let found: ServerPlace? = {
        #if DEBUG
        // The tests' party lives in memory: no account, no network.
        if ProcessInfo.processInfo.environment["PARTY_TEST"] != nil { return nil }
        #endif
        guard let file = Bundle.main.url(forResource: "Server", withExtension: "plist"), let data = try? Data(contentsOf: file),
              let fields = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let url = (fields["URL"] as? String).flatMap(URL.init(string:)), let key = fields["Key"] as? String, !key.isEmpty else { return nil }
        #if !DEBUG
        // A build for the store never talks to a project made for trying things out.
        if fields["Test"] as? Bool != false { return nil }
        #endif
        let google = (fields["GoogleClientID"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return ServerPlace(place: .init(url: url, key: key), googleClientID: google)
    }()
}

/// The session, in the keychain: it outlasts the app and stays on this phone.
struct KeychainVault: SessionVault {
    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.semihtakilan.boardnight.party", kSecAttrAccount: "session"]
    }

    func load() -> PartyServer.Session? {
        var query = item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(PartyServer.Session.self, from: data)
    }

    func save(_ session: PartyServer.Session?) {
        SecItemDelete(item as CFDictionary)
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        var added = item
        added[kSecValueData] = data
        added[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(added as CFDictionary, nil)
    }
}

/// Who is signed in to the party's server on this phone.
///
/// Signing in is Apple's or Google's own window: the app never sees a password. What
/// the window hands back is passed to the server, which answers with a session.
@MainActor
final class Account: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = Account()

    /// Nil when the app has no server to talk to.
    let server: PartyServer?
    @Published private(set) var userID: String?
    /// The name the sign-in gave, to start a profile with.
    private(set) var givenName: String?

    private let googleClientID: String?
    private var appleNonce: String?
    private var web: ASWebAuthenticationSession?

    /// The window was closed without signing in. Nothing to tell the user.
    struct Cancelled: Error {}
    struct Failed: Error {}

    private override init() {
        let found = ServerPlace.found
        let vault = KeychainVault()
        server = found.map { PartyServer(place: $0.place, vault: vault) }
        googleClientID = found?.googleClientID
        userID = found == nil ? nil : vault.load()?.userID
        super.init()
    }

    var isSignedIn: Bool { userID != nil }
    var offersGoogle: Bool { server != nil && googleClientID != nil }

    /// The server stopped taking the session: the phone has to sign in again.
    func lost() {
        userID = nil
    }

    func signOut() async {
        await server?.signOut()
        userID = nil
    }

    /// The account's own row on the server. A party's founder and its members are
    /// profiles, so there has to be one before a party is made or joined.
    func ensureProfile() async throws {
        guard let server else { throw ServerError.signedOut }
        if try await server.profile() == nil {
            try await server.saveProfile(name: Player.tidy(givenName ?? "").isEmpty ? String(localized: "Player") : String(Player.tidy(givenName ?? "").prefix(40)), photo: nil)
        }
    }

    /// The profile takes the name of the player its owner said they are.
    func rename(to name: String) async {
        guard let server, isSignedIn, !name.isEmpty else { return }
        _ = try? await server.saveProfile(name: String(name.prefix(40)), photo: nil)
    }

    // MARK: Apple

    /// Asks for a name and nothing else, and ties the answer to this request.
    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Account.random()
        appleNonce = nonce
        request.requestedScopes = [.fullName]
        request.nonce = Account.hashed(nonce)
    }

    func finish(_ result: Result<ASAuthorization, Error>) async throws {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { throw Cancelled() }
            throw error
        case .success(let authorization):
            guard let server, let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else { throw Failed() }
            let session = try await server.signIn(.apple, idToken: token, nonce: appleNonce)
            // Apple gives the name once, the first time this account signs in to the app.
            if let name = credential.fullName.map({ PersonNameComponentsFormatter.localizedString(from: $0, style: .default) }), !name.isEmpty {
                givenName = name
            }
            userID = session.userID
        }
    }

    // MARK: Google

    /// Google's sign-in page in the system's own browser sheet. The app is handed a
    /// code, trades it for a token that says who signed in, and passes that on.
    func signInWithGoogle() async throws {
        guard let server, let client = googleClientID else { throw Failed() }
        let nonce = Account.random(), verifier = Account.random(), state = Account.random()
        // Google calls the app back on its client id, turned round.
        let scheme = client.split(separator: ".").reversed().joined(separator: ".")
        let redirect = scheme + ":/oauth2redirect"

        var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        page.queryItems = [
            .init(name: "client_id", value: client), .init(name: "redirect_uri", value: redirect),
            .init(name: "response_type", value: "code"), .init(name: "scope", value: "openid email profile"),
            .init(name: "code_challenge", value: Account.base64url(Data(SHA256.hash(data: Data(verifier.utf8))))),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "nonce", value: Account.hashed(nonce)),
            .init(name: "state", value: state),
        ]
        guard let address = page.url else { throw Failed() }
        let back = try await open(address, scheme: scheme)
        let answer = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard answer.first(where: { $0.name == "state" })?.value == state,
              let code = answer.first(where: { $0.name == "code" })?.value else { throw Failed() }

        var trade = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        trade.httpMethod = "POST"
        trade.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let fields = ["client_id": client, "code": code, "code_verifier": verifier, "grant_type": "authorization_code", "redirect_uri": redirect]
        trade.httpBody = Data(fields.map { $0.key + "=" + Account.formValue($0.value) }.joined(separator: "&").utf8)
        let (data, _) = try await URLSession.shared.data(for: trade)
        guard let token = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["id_token"] as? String else { throw Failed() }

        let session = try await server.signIn(.google, idToken: token, nonce: nonce)
        if let name = Account.claim("name", in: token) { givenName = name }
        userID = session.userID
    }

    private func open(_ address: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: address, callbackURLScheme: scheme) { back, error in
                if let back {
                    continuation.resume(returning: back)
                } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                    continuation.resume(throwing: Cancelled())
                } else {
                    continuation.resume(throwing: error ?? Failed())
                }
            }
            session.presentationContextProvider = self
            web = session
            if !session.start() { continuation.resume(throwing: Failed()) }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }

    // MARK: Small things

    /// 32 bytes nobody can guess, in letters a link can carry.
    static func random() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64url(Data(bytes))
    }

    static func hashed(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func formValue(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? ""
    }

    /// One field of what a token says, read without checking it: the server does the checking.
    static func claim(_ name: String, in token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var middle = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while middle.count % 4 != 0 { middle += "=" }
        guard let data = Data(base64Encoded: middle) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?[name] as? String
    }
}
