import UIKit
import CloudKit
import BoardCore

/// Hears from the system when an invitation link is opened. SwiftUI has no word for
/// that, so the app keeps a delegate for this alone.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// The link started the app.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata {
            PartyInbox.deliver(.cloud(metadata))
        }
        take(options.urlContexts.first?.url ?? options.userActivities.compactMap(\.webpageURL).first)
    }

    /// A link to a party on the server, opened while the app was running.
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        take(URLContexts.first?.url)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        take(userActivity.webpageURL)
    }

    private func take(_ link: URL?) {
        if let invite = link.flatMap(ServerParty.invite(in:)) { PartyInbox.deliver(.server(invite)) }
    }

    /// The link was opened while the app was running.
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        PartyInbox.deliver(.cloud(metadata))
    }
}
