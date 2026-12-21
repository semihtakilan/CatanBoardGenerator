import SwiftUI
import SwiftData
import BoardCore

@main
struct CatanBoardGeneratorApp: App {
    @StateObject private var app = AppState()

    init() {
        // Titles in the serif of a game box, on the app's paper.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(Theme.bg)
        bar.shadowColor = .clear
        bar.largeTitleTextAttributes = [.font: UIFont.display(34), .foregroundColor: UIColor(Theme.text)]
        bar.titleTextAttributes = [.font: UIFont.display(17, weight: .semibold), .foregroundColor: UIColor(Theme.text)]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar

        let tabs = UITabBarAppearance()
        tabs.configureWithOpaqueBackground()
        tabs.backgroundColor = UIColor(Theme.card)
        tabs.shadowColor = UIColor(Theme.line)
        UITabBar.appearance().standardAppearance = tabs
        UITabBar.appearance().scrollEdgeAppearance = tabs
        UITabBar.appearance().unselectedItemTintColor = UIColor(Theme.muted)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.light)
                // The app is in Turkish whatever the phone's language, so capitals
                // (i → İ) and dates follow Turkish rules too.
                .environment(\.locale, Locale(identifier: "tr_TR"))
                .tint(Theme.accent)
        }
        .modelContainer(for: [GameMemory.self, Player.self])
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        TabView(selection: $app.tab) {
            // The app opens on tonight's island: its settings are a sheet on the board.
            NavigationStack {
                BoardScreen(route: .liveBoard)
            }
            .tabItem { Label("Tahta", systemImage: "hexagon.fill") }
            .tag(AppTab.board)

            NavigationStack(path: $app.memoriesPath) {
                MemoriesScreen()
                    .navigationDestination(for: GameMemory.self) { MemoryDetailScreen(memory: $0) }
                    .navigationDestination(for: Route.self) { BoardScreen(route: $0) }
            }
            .tabItem { Label("Anılar", systemImage: "crown.fill") }
            .tag(AppTab.memories)

            // A player's games open here too, so their page leads on to the memories.
            NavigationStack {
                PlayersScreen()
                    .navigationDestination(for: Player.self) { PlayerScreen(player: $0) }
                    .navigationDestination(for: GameMemory.self) { MemoryDetailScreen(memory: $0) }
                    .navigationDestination(for: Route.self) { BoardScreen(route: $0) }
            }
            .tabItem { Label("Oyuncular", systemImage: "person.2.fill") }
            .tag(AppTab.players)
        }
    }
}
