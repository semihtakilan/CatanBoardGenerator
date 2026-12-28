import SwiftUI
import BoardCore

extension GameKind {
    /// How the game is played, in the phone's language, for the games that have it written.
    var guide: Guide? {
        guard let id = guideID else { return nil }
        return Guide.load(id, language: Bundle.main.preferredLocalizations.first ?? "en")
    }

    private var guideID: String? {
        switch self {
        case .flip7: return Flip7.id
        case .catan, .harmonies, .other: return nil
        }
    }

    /// The picture of one of the game's cards, as a guide names it.
    func cardPicture(_ name: String) -> String? {
        switch self {
        case .flip7: return "Flip7Card" + name
        case .catan, .harmonies, .other: return nil
        }
    }
}

/// How a game is played: what it is about, how a turn goes, how it is scored, and the rules
/// most often played wrong. It comes up over the game's tool, which stays as it was: a rule
/// is looked up in the middle of a round.
struct GuideSheet: View {
    let kind: GameKind
    private let guide: Guide?
    @Environment(\.dismiss) private var dismiss

    init(kind: GameKind) {
        self.kind = kind
        guide = kind.guide
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let guide {
                ScrollViewReader { page in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 12) {
                                opening(guide)
                                facts(guide)
                                contents(guide, page)
                            }
                            ForEach(Array(guide.sections.enumerated()), id: \.element.id) { index, section in
                                GuideSection(section: section, number: index + 1, kind: kind)
                                    // A section gone to keeps a little air under the sheet's top.
                                    .padding(.top, 8)
                                    .id(section.id)
                            }
                            closing
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                        .padding(.bottom, 28)
                    }
                }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(verbatim: kind.name)
                    .display(18)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("How to play")
                    .type(12, .medium)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 92)
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(SmallButtonStyle(wide: false))
                    .accessibilityIdentifier("guide.close")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    /// The game's emblem, and what the game is.
    private func opening(_ guide: Guide) -> some View {
        Pair(spacing: 14, alignment: .leading) {
            if let emblem = kind.emblem {
                Image(emblem)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 76, height: 76)
                    .accessibilityHidden(true)
            }
            GuideWords(guide.summary, size: 15.5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// How many play, how long, what ends it.
    private func facts(_ guide: Guide) -> some View {
        Pair(spacing: 8, alignment: .leading) {
            ForEach(guide.facts, id: \.kind) { fact in
                VStack(alignment: .leading, spacing: 3) {
                    Text(label(fact.kind)).sectionLabel()
                    Text(verbatim: fact.text)
                        .type(14.5, .semibold)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(PrintPlate(face: Theme.well, radius: 12, line: 1.6, ink: Theme.cardLine, seed: 91))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func label(_ fact: Guide.Fact.Kind) -> LocalizedStringKey {
        switch fact {
        case .players: return "Players"
        case .time: return "Time"
        case .goal: return "Goal"
        }
    }

    /// The sections by name, all of them at a glance: a tap goes to one. At the table it is
    /// one rule that is looked for.
    private func contents(_ guide: Guide, _ page: ScrollViewProxy) -> some View {
        Flow(spacing: 8) {
            ForEach(guide.sections) { section in
                Button {
                    withAnimation(.snappy(duration: 0.3)) { page.scrollTo(section.id, anchor: .top) }
                } label: {
                    Text(verbatim: section.title)
                        .type(14, .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(Theme.soft)
                        .padding(.horizontal, 13)
                        .frame(minHeight: 40)
                        .background(PrintPlate(face: Theme.card, side: Theme.edge, depth: 3, radius: 12, line: 1.7, ink: Theme.cardLine, seed: 83))
                        .padding(.bottom, 4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityIdentifier("guide.jump.\(section.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Whose words these are, and which ones count when they differ.
    private var closing: some View {
        Text("Written in Tablefolk's own words, not the publisher's. Where the rulebook in your box says otherwise, the rulebook is right.")
            .type(13)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One after another on a line, and on to the next line when this one is full.
private struct Flow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let laid = lay(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? laid.width, height: laid.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let laid = lay(subviews, in: bounds.width)
        for (view, spot) in zip(subviews, laid.spots) {
            view.place(at: CGPoint(x: bounds.minX + spot.x, y: bounds.minY + spot.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func lay(_ subviews: Subviews, in width: CGFloat) -> (spots: [CGPoint], width: CGFloat, height: CGFloat) {
        var spots: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, high: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            // No wider than the line: a long name gets smaller instead.
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += high + spacing
                high = 0
            }
            spots.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            high = max(high, size.height)
            widest = max(widest, x - spacing)
        }
        return (spots, widest, y + high)
    }
}

/// A section of the guide: its number and name, and under them what it says.
private struct GuideSection: View {
    let section: Guide.Section
    let number: Int
    let kind: GameKind

    /// The rules played wrong are looked up one at a time: each is a card of its own.
    private var apart: Bool { section.blocks.allSatisfy { $0.kind == .mistake } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(verbatim: "\(number)")
                    .display(15)
                    .foregroundStyle(Theme.onStrong)
                    .frame(width: 28, height: 28)
                    .background(PrintPlate(face: Theme.strong, radius: 14, line: 1.6, seed: 93))
                    .accessibilityHidden(true)
                Text(verbatim: section.title)
                    .display(21)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("guide.section.\(section.id)")
            }
            if apart {
                ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                    GuideBlock(block: block, kind: kind)
                        .padding(.vertical, 13)
                        .padding(.leading, 13)
                        .padding(.trailing, 15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                }
            } else {
                VStack(alignment: .leading, spacing: 15) {
                    ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                        GuideBlock(block: block, kind: kind)
                    }
                }
                .padding(.vertical, 15)
                .padding(.horizontal, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
        }
    }
}

/// One piece of a section, drawn as its kind asks.
private struct GuideBlock: View {
    let block: Guide.Block
    let kind: GameKind

    var body: some View {
        switch block.kind {
        case .text:
            GuideWords(block.text ?? "")
        case .steps:
            list(numbered: true)
        case .points:
            list(numbered: false)
        case .cards:
            example
        case .term:
            term
        case .mistake:
            mistake
        }
    }

    private func list(numbered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array((block.items ?? []).enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: numbered ? "\(index + 1)." : "•")
                        .type(15.5, .bold)
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                        .frame(minWidth: numbered ? 20 : 10, alignment: .leading)
                        .accessibilityHidden(!numbered)
                    GuideWords(item)
                }
            }
        }
    }

    /// A hand laid out in the game's own cards, and what it comes to.
    private var example: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Array(pictures.enumerated()), id: \.offset) { _, picture in
                    Image(picture)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(332.0 / 432.0, contentMode: .fit)
                        .frame(maxWidth: 50)
                        .dusk(0.9)
                }
            }
            .accessibilityHidden(true)
            GuideWords(block.text ?? "", size: 15, weight: .semibold)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(PrintPlate(face: Theme.well, radius: 13, line: 1.6, ink: Theme.cardLine, seed: 95))
    }

    /// A card of the game: its picture if the app has one, its name, and what it does.
    private var term: some View {
        HStack(alignment: .top, spacing: 12) {
            if let picture = pictures.first {
                Image(picture)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(332.0 / 432.0, contentMode: .fit)
                    .frame(width: 38)
                    .dusk(0.9)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: block.title ?? "")
                    .type(16, .bold)
                    .fixedSize(horizontal: false, vertical: true)
                GuideWords(block.text ?? "")
            }
        }
    }

    /// The doubt as the table says it, and the rule that settles it.
    private var mistake: some View {
        HStack(alignment: .top, spacing: 11) {
            HandCut(radius: 1.5, seed: 97, wobble: 0.4)
                .fill(Theme.accent)
                .frame(width: 3.5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: block.title ?? "")
                    .type(16, .bold)
                    .fixedSize(horizontal: false, vertical: true)
                GuideWords(block.text ?? "")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var pictures: [String] {
        (block.cards ?? []).compactMap(kind.cardPicture)
    }
}

/// The guide's running words. A word between two pairs of stars is printed heavier: a guide
/// marks the few words a rule turns on.
private struct GuideWords: View {
    let words: String
    var size: CGFloat = 15.5
    var weight: Font.Weight = .regular

    init(_ words: String, size: CGFloat = 15.5, weight: Font.Weight = .regular) {
        self.words = words
        self.size = size
        self.weight = weight
    }

    var body: some View {
        Text(marked)
            .type(size, weight)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var marked: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: words, options: options)) ?? AttributedString(words)
    }
}
