import SwiftUI
import BoardCore

/// The picture of a counted game that has no photo: the winning total, and the game.
struct ScoreVisual: View {
    let scores: Scoreboard
    var game: String?

    var body: some View {
        GeometryReader { box in
            // A thumbnail has room for the number alone.
            let small = box.size.height < 90
            VStack(spacing: small ? 0 : 4) {
                Text(verbatim: "\(scores.places.first?.total ?? 0)")
                    .font(.display(min(box.size.height * 0.42, 76)))
                    .foregroundStyle(Theme.strong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                if !small {
                    // A game's name is a name: its capitals do not follow the phone's language.
                    Text(verbatim: (game ?? "").uppercased(with: Locale(identifier: "en")))
                        .font(.system(size: box.size.height > 160 ? 14 : 11, weight: .bold))
                        .kerning(1.2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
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

    var body: some View {
        let places = scores.places
        let played = places.contains { $0.total != 0 }
        VStack(spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.element.name) { index, place in
                let first = place.rank == 1 && played
                HStack(spacing: 12) {
                    Text(verbatim: "\(place.rank)")
                        .font(.display(16))
                        .foregroundStyle(first ? Theme.crown : Theme.muted)
                        .frame(width: 20)
                    Avatar(name: place.name, photo: photos[place.name], size: 40, highlighted: first)
                        .overlay(Circle().strokeBorder(first ? Theme.crown : .clear, lineWidth: 2))
                        .overlay(alignment: .top) {
                            if first && final { Crown(size: 15).offset(y: -11) }
                        }
                    Text(place.name)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(verbatim: "\(place.total)")
                        .font(.display(22))
                        .monospacedDigit()
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 14)
                .frame(minHeight: 60)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Place \(place.rank): \(place.name)") + Text(verbatim: ", ") + Text("\(place.total) points"))
                if index < places.count - 1 {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 46)
                }
            }
        }
        .card()
    }
}

/// The points round by round, a column per player, and the totals under them.
struct ScoreTable: View {
    let scores: Scoreboard

    private let column: CGFloat = 58

    /// A small table spreads over the card; a large one keeps its columns and scrolls sideways.
    private var fits: Bool { scores.players.count <= 4 }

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

    private var grid: some View {
        let totals = scores.totals
        return Grid(alignment: .trailing, horizontalSpacing: 6, verticalSpacing: 9) {
            GridRow {
                Text(verbatim: "")
                    .frame(width: 22)
                ForEach(Array(scores.players.enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minWidth: column, maxWidth: fits ? .infinity : column, alignment: .trailing)
                }
            }
            ForEach(Array(scores.rounds.enumerated()), id: \.offset) { number, round in
                GridRow {
                    Text(verbatim: "\(number + 1)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 22, alignment: .leading)
                    ForEach(Array(round.enumerated()), id: \.offset) { _, points in
                        Text(verbatim: "\(points)")
                            .font(.system(size: 15))
                            .monospacedDigit()
                            .foregroundStyle(points == 0 ? Theme.muted : Theme.text)
                            .frame(minWidth: column, maxWidth: fits ? .infinity : column, alignment: .trailing)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Round \(number + 1)") + Text(verbatim: ": " + zip(scores.players, round).map { "\($0) \($1)" }.joined(separator: ", ")))
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            GridRow {
                Image(systemName: "sum")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 22, alignment: .leading)
                    .accessibilityHidden(true)
                ForEach(Array(totals.enumerated()), id: \.offset) { _, total in
                    Text(verbatim: "\(total)")
                        .font(.system(size: 15, weight: .bold))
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
