import SwiftUI
import BoardCore

/// "Yeni ada kur": pick the game, the look and the distribution, then build.
struct SettingsScreen: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                hero

                if let island = app.island {
                    Button {
                        app.openIsland()
                    } label: {
                        HStack(spacing: 12) {
                            MiniBoard(config: island, padding: 5)
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Masadaki ada")
                                    .font(.display(17))
                                Text(app.setupStep > 0 ? "Ada #\(island.seed) · Kurulum yarıda kaldı" : island.label)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Text("Aç")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.accent)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Theme.accent)
                        }
                        .foregroundStyle(Theme.text)
                        .padding(.leading, 10)
                        .padding(.trailing, 14)
                        .frame(minHeight: 68)
                        .card()
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                group("Oyun") {
                    HStack(spacing: 10) {
                        PackCard(pack: .base, title: "Temel oyun", detail: "3–4 oyuncu\n19 parça", selected: app.pack == .base) { app.pack = .base }
                        PackCard(pack: .ext, title: "5–6 genişleme", detail: "5–6 oyuncu\n30 parça", selected: app.pack == .ext) { app.pack = .ext }
                    }
                }

                group("Görünüm") {
                    HStack(spacing: 10) {
                        LookCard(look: .set3d, title: "Bizim 3D set", detail: "Kendi baskı parçalarımız", selected: app.look == .set3d) { app.look = .set3d }
                        LookCard(look: .classic, title: "Klasik", detail: "Düz karton tahta", selected: app.look == .classic) { app.look = .classic }
                    }
                }

                group("Dağılım") {
                    ChoicePills(options: [(Mode.balanced, "Dengeli"), (Mode.random, "Rastgele")], selection: $app.mode)

                    Text(app.mode == .balanced ? "Kaynaklar ve şans adaya eşit yayılır." : "Kural yok, tamamen şans. Kaos sevenlere.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 2)

                    VStack(spacing: 0) {
                        RuleRow(title: "Aynı kaynaklar kümelenmesin", isOn: $app.avoidClusters, locked: app.mode == .random)
                        Divider().overlay(Theme.line)
                        RuleRow(title: "Limanları da karıştır", isOn: $app.shufflePorts, locked: false)
                    }
                    .card()

                    HStack(alignment: .top, spacing: 10) {
                        NumberToken(number: 8, size: 30)
                            .accessibilityHidden(true)
                        Text("Sayı pulları A'dan başlayıp spiral sırayla dizilir. Bu dizilişte 6 ve 8 hiç yan yana gelmez.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.soft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 2)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Yeni ada kur")
        .safeAreaInset(edge: .bottom) {
            Button {
                app.buildIsland()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "dice.fill")
                        .font(.system(size: 22, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Adayı kur")
                            .font(.display(19))
                        Text(app.summary)
                            .font(.system(size: 12, weight: .medium))
                            .opacity(0.82)
                    }
                }
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .background(Color(hex: 0x7E3A20), in: RoundedRectangle(cornerRadius: 18, style: .continuous).offset(y: 4))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 14)
            .background(Theme.bg)
        }
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 15) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.white.opacity(0.09))
                    .frame(width: 72, height: 72)
                if let island = app.island {
                    MiniBoard(config: island, padding: 5)
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    Image(systemName: "hexagon.grid.3x3.fill")
                        .font(.system(size: 37, weight: .medium))
                        .foregroundStyle(Theme.highlight)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("ADA ATÖLYESİ")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .kerning(1.8)
                    .foregroundStyle(Theme.highlight)
                Text("Her oyun\nyeni bir ada")
                    .font(.display(25))
                    .lineSpacing(-2)
                    .foregroundStyle(Color(hex: 0xFFF7E8))
                Text("Kutunu seç, masanı kur.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(hex: 0xD2DCE7))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x073B63), Theme.deepSea], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(alignment: .bottomTrailing) {
                    Circle().stroke(.white.opacity(0.07), lineWidth: 18).frame(width: 112, height: 112).offset(x: 27, y: 39)
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .shadow(color: Theme.deepSea.opacity(0.2), radius: 14, y: 7)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).sectionLabel()
            content()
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
                    PackGlyph(pack: pack, on: selected)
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
    let on: Bool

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
                    context.fill(Hexagon().path(in: rect), with: .color(on ? Theme.chocolate : Color(hex: 0xCDBB9E)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LookCard: View {
    let look: Look
    let title: String
    let detail: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                LookPreview(look: look)
                    .frame(height: 92)
                    .background(look == .set3d ? Theme.navy : Theme.classicSea)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.display(16))
                        Text(detail)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(selected ? Theme.accent : Color(hex: 0xC9B99F))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 2)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Theme.text)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Theme.selected : Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? Theme.accent : Theme.line, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A corner of an island, with the look's real pieces.
private struct LookPreview: View {
    let look: Look

    private static let sample: [(terrain: Terrain, variant: Int, x: Double, y: Double)] = [
        (.pasture, 3, -1, 0), (.forest, 0, 0, 0), (.fields, 0, 1, 0),
        (.hills, 0, -0.5, 0.866), (.mountains, 1, 0.5, 0.866),
    ]

    var body: some View {
        GeometryReader { geo in
            let squash: CGFloat = look == .set3d ? BoardLayout.foreshortening : 1
            let u = geo.size.width / 2.55
            ZStack {
                ForEach(LookPreview.sample.indices, id: \.self) { i in
                    let item = LookPreview.sample[i]
                    let tile = Tile(terrain: item.terrain, number: 0, letter: "", variant: item.variant)
                    TileThumb(tile: tile, look: look)
                        .frame(width: look == .set3d ? u * 84 * BoardLayout.mm : u, height: look == .set3d ? u * 110 * BoardLayout.mm : u * 1.1547)
                        .position(x: geo.size.width / 2 + item.x * u,
                                  y: geo.size.height / 2 + (item.y - 0.433) * u * squash)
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
