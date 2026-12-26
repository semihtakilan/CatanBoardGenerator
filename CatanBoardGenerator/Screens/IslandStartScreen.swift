import SwiftUI
import BoardCore

/// Where the island game begins: the box and the rules are chosen first, and the island is
/// built from them. The last island stays one tap away, to be looked at again during the game.
struct IslandStartScreen: View {
    @EnvironmentObject private var app: AppState

    /// Always the small box to begin with: the larger one is taken out for a larger table only.
    @State private var pack = Pack.base
    @State private var mode = Mode.balanced
    @State private var avoidClusters = true
    @State private var shufflePorts = true
    @State private var prepared = false
    @State private var askRebuild = false

    var body: some View {
        LandPage(land: .catan) {
            VStack(alignment: .leading, spacing: 18) {
                if let island = app.island {
                    NavigationLink(value: GameTool.board) {
                        LastIsland(config: island, underWay: app.setupStep > 0)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("island.last")
                }
                PackChoice(pack: $pack)
                DistributionChoice(mode: $mode, avoidClusters: $avoidClusters, shufflePorts: $shufflePorts)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        // It stands on the shore, which is taller: the last choice always clears it.
        .overlay(alignment: .bottom) {
            Button {
                // A setup under way is not thrown away by a slip of the thumb.
                if app.setupStep > 0 { askRebuild = true } else { build() }
            } label: {
                PrintLabel("Build the island", icon: .dice)
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
            .accessibilityIdentifier("island.build")
        }
        .startOver(isPresented: $askRebuild, action: build)
        .onAppear {
            // The rules are the group's own, and stay as they were left.
            guard !prepared else { return }
            prepared = true
            mode = app.mode
            avoidClusters = app.avoidClusters
            shufflePorts = app.shufflePorts
        }
    }

    private func build() {
        guard app.tools.last != .board else { return }
        app.rebuildIsland(pack: pack, mode: mode, avoidClusters: avoidClusters, shufflePorts: shufflePorts)
        // A new evening, not a shuffle: there is nothing to take back.
        app.forgetBefore()
        app.tools.append(.board)
    }
}

/// The island built last, small, with the box it came from.
private struct LastIsland: View {
    let config: IslandConfig
    let underWay: Bool

    var body: some View {
        HStack(spacing: 12) {
            MiniBoard(config: config, padding: 5)
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Last island")
                    .type(16, .semibold)
                Text(underWay ? String(localized: "Setup in progress") : config.label)
                    .type(13, underWay ? .semibold : .regular)
                    .foregroundStyle(underWay ? Theme.accent : Theme.muted)
            }
            Spacer(minLength: 0)
            PrintIcon(.forward, size: 14)
                .foregroundStyle(Theme.muted)
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
