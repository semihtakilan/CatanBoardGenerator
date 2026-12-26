import SwiftUI
import BoardCore

/// The picture of a counted game that has no photo: the winning total, and the game.
struct ScoreVisual: View {
    let scores: Scoreboard

    var body: some View {
        GeometryReader { box in
            // A thumbnail keeps its foot free for the game's stamp.
            let small = box.size.height < 130
            VStack(spacing: small ? 0 : 4) {
                Text(verbatim: "\(scores.places.first?.total ?? 0)")
                    .font(.display(min(box.size.height * 0.42, 76)))
                    .foregroundStyle(Theme.strong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                Text("points")
                    .textCase(.uppercase)
                    .font(.system(size: box.size.height > 160 ? 14 : (small ? 10 : 11), weight: .bold))
                    .kerning(1.2)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, small ? 12 : 0)
            .frame(width: box.size.width, height: box.size.height)
        }
        .background(Theme.well)
        .accessibilityHidden(true)
    }
}

/// Who finished where: place, face, name and total, the winner under a crown.
struct ScoreRanking: View {
    let scores: Scoreboard
    let photos: [String: Data]
    /// While the game is on nobody has won yet: the leaders are marked, no crown is given.
    var final = true
    /// Who won, where points alone do not say: among players level at the top only the
    /// winner is crowned, and listed first. Those who share a win are all crowned: the scores
    /// name them.
    var winner: String? = nil

    private func won(_ place: Scoreboard.Place) -> Bool {
        if let winners = scores.winners { return winners.contains(place.name) }
        return winner == nil || place.name == winner
    }

    /// The places, with the winner ahead of those level with them.
    private var places: [Scoreboard.Place] {
        let all = scores.places
        guard let winner, let at = all.firstIndex(where: { $0.name == winner }), all[at].rank == 1, at > 0 else { return all }
        var ordered = all
        ordered.insert(ordered.remove(at: at), at: 0)
        return ordered
    }

    var body: some View {
        let places = places
        let played = places.contains { $0.total != 0 }
        VStack(spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.element.name) { index, place in
                let first = place.rank == 1 && played && won(place)
                HStack(spacing: 12) {
                    Text(verbatim: "\(place.rank)")
                        .display(16)
                        .foregroundStyle(first ? Theme.crown : Theme.muted)
                        .frame(minWidth: 20)
                    Avatar(name: place.name, photo: photos[place.name], size: 40, highlighted: first)
                        .overlay(Circle().strokeBorder(first ? Theme.crown : .clear, lineWidth: 2))
                        .overlay(alignment: .top) {
                            if first && final { Crown(size: 15).offset(y: -11) }
                        }
                    Text(place.name)
                        .type(16, .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 4)
                    Text(verbatim: "\(place.total)")
                        .display(22)
                        .monospacedDigit()
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 60)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Place \(place.rank): \(place.name)") + Text(verbatim: ", ") + Text("\(place.total) points"))
                if index < places.count - 1 {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 46).padding(.trailing, 14)
                }
            }
        }
        .card()
    }
}

/// The points round by round, a column per player, and the totals under them. A game
/// scored by kind of points names its lines instead of numbering them.
struct ScoreTable: View {
    let scores: Scoreboard
    /// The lines' names, for a game that is not played in rounds.
    var labels: [String]? = nil

    @ScaledMetric(relativeTo: .footnote) private var column: CGFloat = 58
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The first column: a round's number, or a line's name.
    private var lead: CGFloat { (labels == nil ? 22 : 74) * scale }

    /// A small table spreads over the card; a large one keeps its columns and scrolls sideways.
    private var fits: Bool { scores.players.count <= (typeSize.isAccessibilitySize ? 2 : 4) }

    var body: some View {
        Group {
            if fits {
                grid
            } else {
                ScrollView(.horizontal, showsIndicators: false) { grid }
            }
        }
        .card()
    }

    private func title(_ row: Int) -> String {
        if let labels, labels.indices.contains(row) { return labels[row] }
        return "\(row + 1)"
    }

    private var grid: some View {
        let totals = scores.totals
        return Grid(alignment: .trailing, horizontalSpacing: 6, verticalSpacing: 9) {
            GridRow {
                Text(verbatim: "")
                    .frame(width: lead)
                ForEach(Array(scores.players.enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .type(12, .bold)
                        .foregroundStyle(Theme.muted)
                        .wholeName(name)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: column, maxWidth: fits ? .infinity : column, alignment: .trailing)
                }
            }
            ForEach(Array(scores.rounds.enumerated()), id: \.offset) { number, round in
                GridRow {
                    Text(verbatim: title(number))
                        .type(12, .semibold)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: lead, alignment: .leading)
                    ForEach(Array(round.enumerated()), id: \.offset) { _, points in
                        Text(verbatim: "\(points)")
                            .type(15)
                            .monospacedDigit()
                            .foregroundStyle(points == 0 ? Theme.muted : Theme.text)
                            .frame(minWidth: column, maxWidth: fits ? .infinity : column, alignment: .trailing)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel((labels == nil ? Text("Round \(number + 1)") : Text(verbatim: title(number))) + Text(verbatim: ": " + zip(scores.players, round).map { "\($0) \($1)" }.joined(separator: ", ")))
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            GridRow {
                PrintIcon(.sum, size: 13)
                    .foregroundStyle(Theme.muted)
                    .frame(width: lead, alignment: .leading)
                    .accessibilityHidden(true)
                ForEach(Array(totals.enumerated()), id: \.offset) { _, total in
                    Text(verbatim: "\(total)")
                        .type(15, .bold)
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .frame(minWidth: column, maxWidth: fits ? .infinity : column, alignment: .trailing)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
