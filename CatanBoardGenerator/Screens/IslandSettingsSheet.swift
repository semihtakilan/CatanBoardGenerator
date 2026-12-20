import SwiftUI
import BoardCore

/// Tonight's island's settings, changed without leaving the board: the box, balanced or
/// random, and the rules. It opens on the island's own settings. Nothing changes until
/// "Bu ayarlarla yeni ada kur"; closing the sheet keeps the island and the settings as
/// they were.
struct IslandSettingsSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var pack: Pack
    @State private var mode: Mode
    @State private var avoidClusters: Bool
    @State private var shufflePorts: Bool
    @State private var height: CGFloat = 560

    /// `avoidClustersSetting`: where the settings left the rule. A random island has no
    /// rules, so for one the switch starts from there.
    init(current: IslandConfig, avoidClustersSetting: Bool) {
        _pack = State(initialValue: current.pack)
        _mode = State(initialValue: current.mode)
        _avoidClusters = State(initialValue: current.mode == .balanced ? current.avoidClusters : avoidClustersSetting)
        _shufflePorts = State(initialValue: current.shufflePorts)
    }

    var body: some View {
        // The choices scroll, in case a small screen cannot show them all; the button stays
        // in reach at the bottom.
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Ada ayarları")
                    .font(.display(22))
                    .foregroundStyle(Theme.text)
                PackChoice(pack: $pack)
                DistributionChoice(mode: $mode, avoidClusters: $avoidClusters, shufflePorts: $shufflePorts, showsTokenNote: false)
            }
            .padding(.horizontal, 20)
            .padding(.top, 26)
            .padding(.bottom, 8)
            .background(GeometryReader { geo in
                Color.clear.preference(key: SheetHeight.self, value: geo.size.height)
            })
        }
        .scrollBounceBehavior(.basedOnSize)
        .onPreferenceChange(SheetHeight.self) { height = $0 }
        .safeAreaInset(edge: .bottom) {
            Button {
                app.rebuildIsland(pack: pack, mode: mode, avoidClusters: avoidClusters, shufflePorts: shufflePorts)
                dismiss()
            } label: {
                Label("Bu ayarlarla yeni ada kur", systemImage: "dice.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .background(Theme.bg)
        }
        // Tall enough for the choices and the button below them.
        .presentationDetents([.height(height + 76)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.bg)
    }
}
