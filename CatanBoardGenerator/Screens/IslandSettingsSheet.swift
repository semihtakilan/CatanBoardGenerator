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
                DistributionChoice(mode: $mode, avoidClusters: $avoidClusters, shufflePorts: $shufflePorts)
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

// MARK: Controls

/// A titled section of island settings.
struct ChoiceGroup<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).sectionLabel()
            content
        }
    }
}

/// "Oyun": the box the island is built from.
struct PackChoice: View {
    @Binding var pack: Pack

    var body: some View {
        ChoiceGroup("Oyun") {
            HStack(spacing: 10) {
                PackCard(pack: .base, title: "Temel oyun", detail: "3–4 oyuncu\n19 parça", selected: pack == .base) { pack = .base }
                PackCard(pack: .ext, title: "5–6 genişleme", detail: "5–6 oyuncu\n30 parça", selected: pack == .ext) { pack = .ext }
            }
        }
    }
}

/// "Dağılım": balanced or random, and the rules a balanced island follows.
struct DistributionChoice: View {
    @Binding var mode: Mode
    @Binding var avoidClusters: Bool
    @Binding var shufflePorts: Bool

    var body: some View {
        ChoiceGroup("Dağılım") {
            ChoicePills(options: [(Mode.balanced, "Dengeli"), (Mode.random, "Rastgele")], selection: $mode)

            Text(mode == .balanced ? "Kaynaklar ve şans adaya eşit yayılır." : "Kural yok, tamamen şans. Kaos sevenlere.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 2)

            VStack(spacing: 0) {
                RuleRow(title: "Aynı kaynaklar kümelenmesin", isOn: $avoidClusters, locked: mode == .random)
                Divider().overlay(Theme.line)
                RuleRow(title: "Limanları da karıştır", isOn: $shufflePorts, locked: false)
            }
            .card()
        }
    }
}

private struct PackCard: View {
    let pack: Pack
    let title: String
    let detail: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    PackGlyph(pack: pack, color: selected ? Theme.chocolate : Color(hex: 0xCDBB9E))
                        .frame(width: 54, height: 48)
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(selected ? Theme.accent : Color(hex: 0xC9B99F))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.display(17))
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Theme.text)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(selected ? Theme.selected : Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? Theme.accent : Theme.line, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The outline of the island each box builds.
private struct PackGlyph: View {
    let pack: Pack
    let color: Color

    var body: some View {
        Canvas { context, size in
            let rows = Rules.rows(pack)
            let widest = CGFloat(rows.max() ?? 1)
            let tall = CGFloat(rows.count - 1) * 0.866 + 1.1547
            let u = min(size.width / widest, size.height / tall)
            let top = (size.height - tall * u) / 2
            for (r, n) in rows.enumerated() {
                let left = (size.width - CGFloat(n) * u) / 2
                for c in 0..<n {
                    let rect = CGRect(x: left + CGFloat(c) * u, y: top + CGFloat(r) * 0.866 * u, width: u, height: u * 1.1547).insetBy(dx: 0.7, dy: 0.7)
                    context.fill(Hexagon().path(in: rect), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct RuleRow: View {
    let title: String
    @Binding var isOn: Bool
    /// Random mode has no rules: the switch shows off and cannot be changed.
    let locked: Bool

    var body: some View {
        Toggle(title, isOn: locked ? .constant(false) : $isOn)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.text)
            .tint(Theme.switchOn)
            .disabled(locked)
            .opacity(locked ? 0.45 : 1)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
    }
}
