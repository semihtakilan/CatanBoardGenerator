import SwiftUI
import BoardCore

/// Tonight's island's settings, changed without leaving the board: the box, balanced or
/// random, and the rules. It opens on the island's own settings. Those change nothing until
/// "Build with these settings"; closing the sheet keeps the island and the settings as
/// they were. Only the look of the pieces, which leaves the island alone, changes at once.
struct IslandSettingsSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var pack: Pack
    @State private var mode: Mode
    @State private var avoidClusters: Bool
    @State private var shufflePorts: Bool
    @State private var height: CGFloat = 560
    @State private var askRebuild = false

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
                HStack {
                    Text("Island settings")
                        .font(.display(22))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(SmallButtonStyle(wide: false))
                }
                LookChoice()
                PackChoice(pack: $pack)
                DistributionChoice(mode: $mode, avoidClusters: $avoidClusters, shufflePorts: $shufflePorts)
                AboutLine()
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
                if app.setupStep > 0 { askRebuild = true } else { rebuild() }
            } label: {
                PrintLabel("Build with these settings", icon: .dice)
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
        .startOver(isPresented: $askRebuild, step: app.setupStep + 1, action: rebuild)
    }

    private func rebuild() {
        app.rebuildIsland(pack: pack, mode: mode, avoidClusters: avoidClusters, shufflePorts: shufflePorts)
        dismiss()
    }
}

/// The app's version and its privacy policy, on the one settings surface the app has.
struct AboutLine: View {
    /// Where the privacy policy is published (the `docs` folder of the repository).
    static let privacyPolicy = URL(string: "https://semihtakilan.github.io/CatanBoardGenerator/privacy.html")!

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        HStack(spacing: 6) {
            Text("Version \(version)")
            Text(verbatim: "·")
            Link("Privacy policy", destination: AboutLine.privacyPolicy)
                .foregroundStyle(Theme.accent)
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.muted)
        .frame(maxWidth: .infinity)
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

/// "Look": the owners' printed set, or flat cardboard.
private struct LookChoice: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ChoiceGroup(String(localized: "Look")) {
            ChoicePills(options: [(Look.set3d, String(localized: "3D set")), (Look.classic, String(localized: "Classic"))], selection: $app.look)
            Text("Changes right away, the island stays the same.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 2)
        }
    }
}

/// "Game": the box the island is built from.
struct PackChoice: View {
    @Binding var pack: Pack

    var body: some View {
        ChoiceGroup(String(localized: "Game")) {
            HStack(spacing: 10) {
                PackCard(pack: .base, title: String(localized: "Base game"), detail: String(localized: "3–4 players\n19 tiles"),
                         selected: pack == .base) { pack = .base }
                PackCard(pack: .ext, title: String(localized: "5–6 extension"), detail: String(localized: "5–6 players\n30 tiles"),
                         selected: pack == .ext) { pack = .ext }
            }
        }
    }
}

/// "Distribution": balanced or random, and the rules a balanced island follows.
struct DistributionChoice: View {
    @Binding var mode: Mode
    @Binding var avoidClusters: Bool
    @Binding var shufflePorts: Bool

    var body: some View {
        ChoiceGroup(String(localized: "Distribution")) {
            ChoicePills(options: [(Mode.balanced, String(localized: "Balanced")), (Mode.random, String(localized: "Random"))], selection: $mode)

            Text(mode == .balanced ? "Resources and luck are spread evenly over the island." : "No rules, pure luck. For those who like chaos.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 2)

            VStack(spacing: 0) {
                RuleRow(title: String(localized: "Keep same resources apart"), isOn: $avoidClusters, locked: mode == .random)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 14)
                RuleRow(title: String(localized: "Shuffle the ports too"), isOn: $shufflePorts, locked: false)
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
                    PackGlyph(pack: pack, color: selected ? Theme.strong : Theme.edge)
                        .frame(width: 54, height: 48)
                    Spacer(minLength: 0)
                    if selected {
                        PrintDisc(icon: .check, size: 26, flat: true)
                    } else {
                        PrintPlate(face: Theme.well, radius: 13, line: 1.6, ink: Theme.cardLine, seed: 5).frame(width: 26, height: 26)
                    }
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
            .card(face: selected ? Theme.selected : Theme.card, ink: selected ? Theme.accent : Theme.cardLine, line: selected ? 2.4 : 1.6)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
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
            .toggleStyle(PrintToggleStyle())
            .disabled(locked)
            .opacity(locked ? 0.45 : 1)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
    }
}
