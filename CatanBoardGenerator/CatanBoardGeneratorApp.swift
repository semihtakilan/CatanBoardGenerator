import SwiftUI
import SwiftData
import BoardCore

@main
struct CatanBoardGeneratorApp: App {
    @StateObject private var app = AppState()
    @StateObject private var updates = UpdateCheck()

    init() {
        // Titles in the serif of a game box, on the app's paper. The colours follow the
        // phone's appearance by themselves.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = Theme.UI.bg
        bar.shadowColor = .clear
        bar.largeTitleTextAttributes = [.font: UIFont.display(34), .foregroundColor: Theme.UI.text]
        bar.titleTextAttributes = [.font: UIFont.display(17, weight: .semibold), .foregroundColor: Theme.UI.text]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar

        let tabs = UITabBarAppearance()
        tabs.configureWithOpaqueBackground()
        tabs.backgroundColor = Theme.UI.card
        tabs.shadowColor = Theme.UI.line
        UITabBar.appearance().standardAppearance = tabs
        UITabBar.appearance().scrollEdgeAppearance = tabs
        UITabBar.appearance().unselectedItemTintColor = Theme.UI.muted
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(updates)
                .tint(Theme.accent)
        }
        .modelContainer(for: [GameMemory.self, Player.self])
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var updates: UpdateCheck
    @Environment(\.openURL) private var openURL

    var body: some View {
        TabView(selection: $app.tab) {
            // The app opens on tonight's island: its settings are a sheet on the board.
            NavigationStack {
                BoardScreen(route: .liveBoard)
            }
            .tabItem { Label("Board", systemImage: "hexagon.fill") }
            .tag(AppTab.board)

            NavigationStack(path: $app.memoriesPath) {
                MemoriesScreen()
                    .navigationDestination(for: GameMemory.self) { MemoryDetailScreen(memory: $0) }
                    .navigationDestination(for: Route.self) { BoardScreen(route: $0) }
            }
            .tabItem { Label("Memories", systemImage: "crown.fill") }
            .tag(AppTab.memories)

            // A player's games open here too, so their page leads on to the memories.
            NavigationStack {
                PlayersScreen()
                    .navigationDestination(for: Player.self) { PlayerScreen(player: $0) }
                    .navigationDestination(for: GameMemory.self) { MemoryDetailScreen(memory: $0) }
                    .navigationDestination(for: Route.self) { BoardScreen(route: $0) }
            }
            .tabItem { Label("Players", systemImage: "person.2.fill") }
            .tag(AppTab.players)
        }
        // Once at launch: if the App Store has a newer version, offer it.
        .task { await updates.run() }
        .alert("A new version is available", isPresented: $updates.offering, presenting: updates.offer) { release in
            Button("Update") { openURL(release.page) }
            Button("Later", role: .cancel) {}
        } message: { release in
            Text("Version \(release.version) is on the App Store.")
        }
    }
}
