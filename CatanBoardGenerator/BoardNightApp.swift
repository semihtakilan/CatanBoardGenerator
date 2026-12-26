import SwiftUI
import SwiftData
import BoardCore

@main
struct BoardNightApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var app = AppState()
    @StateObject private var updates = UpdateCheck()
    @StateObject private var counter = CounterStore()
    @StateObject private var harmonies = HarmoniesStore()
    @StateObject private var party: PartyStore
    private let container: ModelContainer

    init() {
        #if DEBUG
        // A test that needs an empty phone says so.
        if ProcessInfo.processInfo.environment["FRESH_START"] != nil { BoardNightApp.forgetEverything() }
        #endif

        // The phone's own store. The party reads and writes it through the same door
        // as the screens. The store itself stays out of iCloud: with the app's iCloud
        // entitlement SwiftData would otherwise try to mirror all of it there by itself,
        // and refuse to open. Only what a party shares leaves the phone, through `PartyStore`.
        let container: ModelContainer
        do {
            container = try ModelContainer(for: GameMemory.self, Player.self, MemoryComment.self,
                                           configurations: ModelConfiguration(cloudKitDatabase: .none))
        } catch {
            fatalError("The app's data could not be opened: \(error)")
        }
        self.container = container
        #if DEBUG
        BoardNightApp.hangSamples(in: container.mainContext)
        #endif
        _party = StateObject(wrappedValue: PartyStore(context: container.mainContext))

        // Titles in the serif of a game box, on the app's paper. The colours follow the
        // phone's appearance by themselves.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = Theme.UI.bg
        bar.shadowColor = .clear
        bar.largeTitleTextAttributes = [.font: UIFont.display(38), .foregroundColor: Theme.UI.text]
        bar.titleTextAttributes = [.font: UIFont.display(17, weight: .semibold), .foregroundColor: Theme.UI.text]
        let back = PrintIcon.Name.back.picture(17, before: 6)
        bar.setBackIndicatorImage(back, transitionMaskImage: back)
        UINavigationBar.appearance().standardAppearance = bar
        // At the top of a page the bar is clear, so the sky behind the title shows; once the
        // page scrolls under it, it turns to paper.
        let clear = UINavigationBarAppearance(barAppearance: bar)
        clear.configureWithTransparentBackground()
        clear.setBackIndicatorImage(back, transitionMaskImage: back)
        clear.largeTitleTextAttributes = bar.largeTitleTextAttributes
        clear.titleTextAttributes = bar.titleTextAttributes
        UINavigationBar.appearance().scrollEdgeAppearance = clear
        UINavigationBar.appearance().compactAppearance = bar

        let tabs = UITabBarAppearance()
        tabs.configureWithOpaqueBackground()
        tabs.backgroundColor = Theme.UI.card
        tabs.shadowColor = Theme.UI.line
        UITabBar.appearance().standardAppearance = tabs
        UITabBar.appearance().scrollEdgeAppearance = tabs
        UITabBar.appearance().unselectedItemTintColor = Theme.UI.muted
    }

    #if DEBUG
    /// Settings, tonight's island, memories, players and the party: all gone, as on a
    /// phone that has just installed the app.
    private static func forgetEverything() {
        if let bundle = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: bundle) }
        let files = FileManager.default
        guard let folder = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let kept = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in kept { try? files.removeItem(at: file) }
    }

    /// For looking at a full memories tab: `SAMPLE_MEMORIES` is how many game nights to make
    /// up, a week apart, and `SAMPLE_PHOTOS` a folder with photos for some of them.
    private static func hangSamples(in context: ModelContext) {
        let wishes = ProcessInfo.processInfo.environment
        guard let count = wishes["SAMPLE_MEMORIES"].flatMap(Int.init), count > 0 else { return }
        let photos = wishes["SAMPLE_PHOTOS"].flatMap { folder in
            try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("photo") }.sorted { $0.path < $1.path }.compactMap { try? Data(contentsOf: $0) }
        } ?? []
        let names = ["Kuzey", "Güney", "Doğu", "Batı"], today = Calendar.current.startOfDay(for: Date())
        names.forEach { context.insert(Player(name: $0)) }
        for week in (0..<count).reversed() {
            let date = Calendar.current.date(byAdding: .day, value: -7 * week, to: today) ?? today
            let memory = GameMemory(date: date, winner: names[week % 4], players: names)
            memory.kind = [.catan, .flip7, .harmonies, .flip7, .catan][week % 5]
            if !photos.isEmpty, week % 4 != 2 {
                memory.photo = photos[week % photos.count]
            } else if memory.kind == .catan {
                memory.board = IslandConfig(pack: .base, mode: .balanced, avoidClusters: true, shufflePorts: true, seed: 40 + week)
            } else {
                memory.scores = Scoreboard(players: names, rounds: [names.indices.map { $0 == week % 4 ? 62 + week : 40 + $0 }])
            }
            if week == 0 { memory.note = "Son turda uzun yolu kaptı!" }
            context.insert(memory)
        }
        try? context.save()
    }
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(updates)
                .environmentObject(counter)
                .environmentObject(harmonies)
                .environmentObject(party)
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var updates: UpdateCheck
    @EnvironmentObject private var party: PartyStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    /// The app went to the background and has not been looked at since.
    @State private var wasAway = false
    #if DEBUG
    @Environment(\.modelContext) private var modelContext
    #endif

    var body: some View {
        TabView(selection: $app.tab) {
            // Every game's own tool: the island's map and setup, the card game's counter.
            // Picking one opens it; the app itself always opens on their list.
            NavigationStack(path: $app.tools) {
                GamesScreen()
                    .navigationDestination(for: GameTool.self) { tool in
                        switch tool {
                        case .island: BoardScreen(route: .liveBoard)
                        case .flip7: CounterScreen()
                        case .harmonies: HarmoniesScreen()
                        }
                    }
            }
            .tabItem { Label("tab.games", image: "TabGames") }
            .tag(AppTab.games)

            NavigationStack(path: $app.memoriesPath) {
                MemoriesScreen()
                    .navigationDestination(for: GameMemory.self) { MemoryDetailScreen(memory: $0) }
                    .navigationDestination(for: Route.self) { BoardScreen(route: $0) }
            }
            .tabItem { Label("Memories", image: "TabMemories") }
            .tag(AppTab.memories)

            // A player's games open here too, so their page leads on to the memories.
            NavigationStack {
                PlayersScreen()
                    .navigationDestination(for: Player.self) { PlayerScreen(player: $0) }
                    .navigationDestination(for: GameMemory.self) { MemoryDetailScreen(memory: $0) }
                    .navigationDestination(for: Route.self) { BoardScreen(route: $0) }
            }
            .tabItem { Label("Players", image: "TabPlayers") }
            .tag(AppTab.players)
        }
        // As the app opens, and when it comes back to the front after a while: if the
        // App Store has a newer version, offer it.
        .task { await updates.run() }
        .onChange(of: scenePhase) { _, phase in
            // Only a return from the background counts: the camera, the photo picker and
            // the system's own sheets also make the app active again.
            if phase == .background {
                wasAway = true
            } else if phase == .active && wasAway {
                wasAway = false
                Task { await updates.run() }
            }
        }
        .alert("A new version is available", isPresented: $updates.offering, presenting: updates.offer) { release in
            Button("Update") { openURL(release.page) }
            Button("Later", role: .cancel) {}
        } message: { release in
            Text("Version \(release.version) is on the App Store.")
        }
        .background(partyLayer)
    }

    /// The party's own sheet and alert. They hang on a layer of their own, so they do
    /// not get in the way of the update offer's.
    private var partyLayer: some View {
        Color.clear
            // A friend's link opened the app, or was opened while it ran.
            .task {
                await party.launched()
                #if DEBUG
                if PartySelfTest.wanted { await PartySelfTest.run(party: party, context: modelContext) }
                #endif
            }
            .onReceive(NotificationCenter.default.publisher(for: PartyInbox.arrived)) { _ in
                Task { await party.open(PartyInbox.take()) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await party.refresh() } }
            }
            .sheet(isPresented: Binding(get: { party.joining != nil }, set: { if !$0 { party.joining = nil } })) {
                PartyJoinSheet()
            }
            .alert(party.notice?.title ?? "", isPresented: Binding(get: { party.notice != nil }, set: { if !$0 { party.notice = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(party.notice?.message ?? "")
            }
    }
}
