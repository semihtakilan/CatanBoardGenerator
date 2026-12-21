import SwiftUI
import BoardCore

/// A version of the app on the App Store.
struct StoreRelease: Equatable {
    let version: String
    /// The app's page on the App Store, where it is updated.
    let page: URL
}

/// Asks the App Store, once at launch, whether it has a later version of the app than
/// this one. If it does, the app offers the update; "Later" leaves it until the next
/// launch. Nothing is shown when the phone is offline, when the store cannot be reached,
/// or while the app is not on the store yet.
@MainActor
final class UpdateCheck: ObservableObject {
    /// The later version to offer, if there is one.
    @Published var offer: StoreRelease?
    private var asked = false

    /// Whether the offer is on screen. Closing it drops the offer.
    var offering: Bool {
        get { offer != nil }
        set { if !newValue { offer = nil } }
    }

    func run() async {
        guard !asked else { return }
        asked = true
        let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        #if DEBUG
        // Tests say what the store has, so they need no network: "off" for nothing, or a
        // version number such as "9.0".
        if let pretend = ProcessInfo.processInfo.environment["UPDATE_CHECK"] {
            if pretend != "off", AppVersion.isNewer(pretend, than: installed), let page = URL(string: "https://apps.apple.com") {
                offer = StoreRelease(version: pretend, page: page)
            }
            return
        }
        #endif
        guard let bundleID = Bundle.main.bundleIdentifier, !installed.isEmpty else { return }
        // The store of the phone's region first: an app may not be sold everywhere.
        var listing = await AppStore.listing(bundleID: bundleID, region: Locale.current.region?.identifier)
        if listing == nil { listing = await AppStore.listing(bundleID: bundleID, region: nil) }
        guard let listing, AppVersion.isNewer(listing.version, than: installed) else { return }
        // A version this phone's system cannot run is not offered.
        if let needs = listing.minimumOsVersion, AppVersion.isNewer(needs, than: UIDevice.current.systemVersion) { return }
        offer = StoreRelease(version: listing.version, page: listing.trackViewUrl)
    }
}

/// The App Store's public lookup: what it lists for an app.
enum AppStore {
    struct Listing: Decodable {
        let version: String
        let trackViewUrl: URL
        let minimumOsVersion: String?
    }

    private struct Answer: Decodable {
        let results: [Listing]
    }

    /// The app's listing in a region's store (the store's default region when nil), or
    /// nil if it is not listed there or the store did not answer.
    static func listing(bundleID: String, region: String?) async -> Listing? {
        var address = URLComponents(string: "https://itunes.apple.com/lookup")
        address?.queryItems = [URLQueryItem(name: "bundleId", value: bundleID)]
            + (region.map { [URLQueryItem(name: "country", value: $0.lowercased())] } ?? [])
        guard let url = address?.url else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }
        return answer.results.first
    }
}
