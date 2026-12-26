import SwiftUI
import SwiftData
import BoardCore

/// Who finished a hand, or that nobody did.
private enum Finisher: Hashable {
    case seat(Int), nobody

    init(_ seat: Int?) { self = seat.map(Finisher.seat) ?? .nobody }

    var seat: Int? {
        if case .seat(let seat) = self { return seat }
        return nil
    }
}

extension Okey.Finish {
    var title: String {
        switch self {
        case .normal: return String(localized: "Ordinary")
        case .okey: return String(localized: "Okey thrown last")
        case .pairs: return String(localized: "With pairs")
        case .pairsOkey: return String(localized: "Pairs + okey")
        }
    }
}

extension Okey101.Finish {
    var title: String {
        switch self {
        case .normal: return String(localized: "Ordinary")
        case .okey: return String(localized: "Okey thrown last")
        case .pairs: return String(localized: "With pairs")
        case .pairsOkey: return String(localized: "Pairs + okey")
        case .straight: return String(localized: "Straight from the hand")
        case .straightOkey: return String(localized: "Straight + okey")
        }
    }
}

/// Things to pick one of, in rows that wrap.
private struct ChoiceFlow<Value: Hashable>: View {
    let options: [(value: Value, title: String, note: String?, id: String)]
    @Binding var selection: Value?

    var body: some View {
        FlowRow(spacing: 8) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: option.title)
                            .type(15, .semibold)
                        if let note = option.note {
                            Text(verbatim: note)
                                .type(13, .medium)
                                .opacity(0.75)
                        }
                    }
                    .lineLimit(1)
                    .foregroundStyle(on ? Theme.onStrong : Theme.soft)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(PrintPlate(face: on ? Theme.strong : Theme.card, side: on ? nil : Theme.edge, depth: on ? 0 : 3, radius: 12, line: 1.7,
                                           ink: Theme.cardLine, seed: 81 + option.title.count))
                    .offset(y: on ? 3 : 0)
                    .padding(.bottom, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: [option.title, option.note].compactMap { $0 }.joined(separator: ", ")))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(option.id)
            }
        }
    }
}

/// The faces at the table, to say who finished: a tap crowns one.
private struct FinisherPicker: View {
    let players: [String]
    @Binding var finisher: Finisher?

    @Query(sort: \Player.createdAt) private var roster: [Player]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let photos = roster.photos
        VStack(alignment: .leading, spacing: 8) {
            Text("Who finished?").sectionLabel()
            LazyVGrid(columns: .faces(typeSize), spacing: 12) {
                ForEach(Array(players.enumerated()), id: \.offset) { seat, name in
                    let on = finisher == .seat(seat)
                    Button {
                        finisher = .seat(seat)
                    } label: {
                        FaceCell(name: name, photo: photos[name], size: 54, crowned: on)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: name))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("finisher.\(seat)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .card()
            ChoiceFlow(options: [(value: Finisher.nobody, title: String(localized: "Nobody, the tiles ran out"), note: nil, id: "finisher.nobody")],
                       selection: $finisher)
        }
    }
}

/// The frame of both sheets: title, way out, and the button that writes the hand.
private struct HandFrame<Content: View>: View {
    let title: String
    /// Something was entered that is not kept yet.
    let changed: Bool
    /// What is still missing. Nil once the hand can be written.
    let missing: String?
    /// The keyboard is up: the foot of the sheet only puts it away, and leaves the rest its room.
    var typing: FocusState<Int?>.Binding?
    let save: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss
    @State private var askLeave = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(verbatim: title).sheetTitle()
                HStack {
                    Button("Cancel") { if changed { askLeave = true } else { dismiss() } }
                        .buttonStyle(SmallButtonStyle(wide: false))
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            Group {
                if let typing, typing.wrappedValue != nil {
                    HStack {
                        Spacer()
                        Button("Close the keyboard") { typing.wrappedValue = nil }
                            .buttonStyle(SmallButtonStyle(strong: true, wide: false))
                            .accessibilityIdentifier("hand.typed")
                    }
                    .padding(.vertical, 2)
                } else {
                    VStack(spacing: 8) {
                        if let missing {
                            Text(verbatim: missing)
                                .type(13)
                                .foregroundStyle(Theme.muted)
                                .multilineTextAlignment(.center)
                        }
                        Button("Write the hand") { save(); dismiss() }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(missing != nil)
                            .accessibilityIdentifier("hand.save")
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                }
            }
            .padding(.horizontal, 20)
            .background(Theme.bg)
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .interactiveDismissDisabled(changed)
        .alert("Leave without saving?", isPresented: $askLeave) {
            Button("Leave", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("What you entered for this hand will be gone.")
        }
    }
}

// MARK: Okey

struct OkeyHandSheet: View {
    let game: Okey.Game
    /// The last hand is put right, instead of a new one entered.
    let correcting: Bool

    @EnvironmentObject private var store: OkeyStore
    @State private var finisher: Finisher?
    @State private var finish: Okey.Finish?
    /// Who showed the tile matching the indicator: nobody, mostly.
    @State private var shower: Finisher?
    private let opened: [AnyHashable?]

    init(game: Okey.Game, correcting: Bool) {
        self.game = game
        self.correcting = correcting
        let last = correcting ? game.hands.last : nil
        let finisher = last.map { Finisher($0.finisher) }, finish = last?.finish ?? .normal, shower = Finisher(last?.shower)
        _finisher = State(initialValue: finisher)
        _finish = State(initialValue: finish)
        _shower = State(initialValue: shower)
        opened = [finisher, finish, shower]
    }

    private var hand: Okey.Hand { .init(finisher: finisher?.seat, finish: finish ?? .normal, shower: shower?.seat) }

    var body: some View {
        HandFrame(title: String(localized: "Hand \(correcting ? game.hands.count : game.handNumber)"), changed: opened != [finisher, finish, shower],
                  missing: finisher == nil ? String(localized: "Pick who finished.") : nil, save: save) {
            FinisherPicker(players: game.players, finisher: $finisher)
            if finisher?.seat != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("How?").sectionLabel()
                    ChoiceFlow(options: Okey.Finish.allCases.map { (value: $0, title: $0.title, note: "−\($0.loss)", id: "finish.\($0.rawValue)") }, selection: $finish)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Who showed the indicator?").sectionLabel()
                ChoiceFlow(options: [(value: Finisher.nobody, title: String(localized: "Nobody"), note: nil, id: "shower.nobody")]
                           + game.players.enumerated().map { (value: Finisher.seat($0.offset), title: $0.element, note: nil, id: "shower.\($0.offset)") },
                           selection: $shower)
                Text("It takes \(Okey.shown) point off the others.")
                    .type(13)
                    .foregroundStyle(Theme.muted)
            }
        }
        .sensoryFeedback(.selection, trigger: hand)
    }

    private func save() {
        withAnimation(.snappy(duration: 0.25)) {
            store.change { if correcting { $0.correct(hand) } else { $0.add(hand) } }
        }
    }
}

// MARK: 101

struct Okey101HandSheet: View {
    let game: Okey101.Game
    let correcting: Bool

    @EnvironmentObject private var store: Okey101Store
    @State private var finisher: Finisher?
    @State private var finish: Okey101.Finish?
    @State private var rests: [Okey101.Rest]
    /// The seat whose points are being written by hand.
    @State private var writing: Int?
    @State private var text = ""
    /// The seat whose tiles are being typed.
    @FocusState private var typing: Int?
    private let opened: Okey101.Hand
    private let openedFinisher: Finisher?

    init(game: Okey101.Game, correcting: Bool) {
        self.game = game
        self.correcting = correcting
        let last = correcting ? game.hands.last : nil
        let rests = last?.rests ?? game.players.map { _ in Okey101.Rest() }
        openedFinisher = last.map { Finisher($0.finisher) }
        opened = Okey101.Hand(finisher: last?.finisher, finish: last?.finish ?? .normal, rests: rests, mistakes: last?.mistakes ?? game.mistakes)
        _finisher = State(initialValue: openedFinisher)
        _finish = State(initialValue: last?.finish ?? .normal)
        _rests = State(initialValue: rests)
    }

    private var hand: Okey101.Hand {
        Okey101.Hand(finisher: finisher?.seat, finish: finish ?? .normal, rests: rests, mistakes: opened.mistakes)
    }

    /// Whether what this player had left counts: not for the one who finished, nor their
    /// partner, nor where nobody else had opened.
    private func counts(_ seat: Int) -> Bool {
        guard let done = finisher?.seat else { return true }
        return seat != done && !(game.partners && seat == Partners.across(done)) && !hand.finish.nobodyOpened
    }

    /// Someone opened, but nothing was said of what they had left.
    private var blank: Int? {
        rests.indices.first { counts($0) && rests[$0].opening != .none && rests[$0].tiles == 0 && rests[$0].okeys == 0 && rests[$0].written == nil }
    }

    private var missing: String? {
        if finisher == nil { return String(localized: "Pick who finished.") }
        return blank.map { String(localized: "Enter what \(game.players[$0]) had left.") }
    }

    var body: some View {
        let points = game.points(of: hand)
        HandFrame(title: String(localized: "Hand \(correcting ? game.hands.count : game.handNumber)"), changed: hand != opened || finisher != openedFinisher,
                  missing: missing, typing: $typing, save: save) {
            FinisherPicker(players: game.players, finisher: $finisher)
            // Without doubling every finish counts the same, but for one before anybody opened.
            if finisher?.seat != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("How?").sectionLabel()
                    ChoiceFlow(options: finishes.map { (value: $0, title: $0.title, note: game.doubling && $0.factor > 1 ? "×\($0.factor)" : nil, id: "finish.\($0.rawValue)") },
                               selection: $finish)
                }
            }
            if finisher != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Points of this hand").sectionLabel()
                    ForEach(game.players.indices, id: \.self) { seat in
                        row(seat, points: points[seat])
                    }
                    Text("Tap a total to write another number.")
                        .type(13)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: hand.finisher)
        .sensoryFeedback(.selection, trigger: hand.finish)
        .alert(writing.map { game.players[$0] } ?? "", isPresented: Binding(get: { writing != nil }, set: { if !$0 { writing = nil } }), presenting: writing) { seat in
            // Points may be below nothing, and the number pad has no minus.
            TextField("Points", text: $text)
                .keyboardType(.numbersAndPunctuation)
            Button("Write") { write(seat) }
            if rests[seat].written != nil {
                Button("Count it again") { rests[seat].written = nil }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The points of this hand, penalties included.")
        }
    }

    private var finishes: [Okey101.Finish] { game.doubling ? Okey101.Finish.allCases : [.normal, .straight] }

    private func row(_ seat: Int, points: Int) -> some View {
        let name = game.players[seat], rest = rests[seat]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .type(16, .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let line = line(seat) {
                        Text(verbatim: line)
                            .type(12, .medium)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 4)
                Button {
                    text = "\(points)"
                    writing = seat
                } label: {
                    HStack(spacing: 7) {
                        Text(verbatim: "\(points)")
                            .display(22)
                            .monospacedDigit()
                            .foregroundStyle(rest.written != nil ? Theme.accent : Theme.text)
                            .contentTransition(.numericText())
                        PrintIcon(.pencil, size: 14)
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: name + ": ") + Text("\(points) points"))
                .accessibilityIdentifier("points.\(seat)")
            }
            if counts(seat) && rest.written == nil {
                ChoicePills(options: [(value: Okey101.Opening.none, title: String(localized: "Not opened")),
                                      (value: .runs, title: String(localized: "Opened")),
                                      (value: .pairs, title: String(localized: "With pairs"))],
                            selection: $rests[seat].opening, compact: true)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("opening.\(seat)")
                if rest.opening != .none { left(seat, name: name) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .card()
    }

    /// The sum of the tiles left, and the okeys among them.
    private func left(_ seat: Int, name: String) -> some View {
        HStack(spacing: 8) {
            Text("Tiles left")
                .type(14, .medium)
                .foregroundStyle(Theme.soft)
            TextField("", text: Binding(
                get: { rests[seat].tiles == 0 ? "" : "\(rests[seat].tiles)" },
                set: { rests[seat].tiles = min(Int($0.filter(\.isNumber).prefix(3)) ?? 0, 300) }
            ), prompt: Text(verbatim: "0").foregroundColor(Theme.muted))
                .keyboardType(.numberPad)
                .focused($typing, equals: seat)
                .multilineTextAlignment(.center)
                .type(17, .bold)
                .frame(width: 62)
                .frame(minHeight: 44)
                .background(PrintPlate(face: Theme.well, radius: 10, line: 1.6, ink: Theme.cardLine, seed: 71))
                .accessibilityLabel("Sum of the tiles left: \(name)")
                .accessibilityIdentifier("tiles.\(seat)")
            Spacer(minLength: 4)
            Text("Okey")
                .type(14, .medium)
                .foregroundStyle(Theme.soft)
            CountStep(value: $rests[seat].okeys, range: 0...2, id: "okeys.\(seat)", name: String(localized: "Okeys left, \(name)"))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    /// Under the name: finished, partner of who did, penalties.
    private func line(_ seat: Int) -> String? {
        var parts: [String] = []
        if let done = finisher?.seat {
            if seat == done { parts.append(String(localized: "Finished")) }
            else if game.partners && seat == Partners.across(done) { parts.append(String(localized: "Partner of \(game.players[done])")) }
            else if hand.finish.nobodyOpened { parts.append(String(localized: "Not opened")) }
        }
        if opened.mistakes[seat] > 0 { parts.append(String(localized: "+\(opened.mistakes[seat] * Okey101.base) penalty")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func write(_ seat: Int) {
        // The keyboard may offer a true minus sign.
        let typed = text.replacingOccurrences(of: "−", with: "-").trimmingCharacters(in: .whitespaces)
        guard let points = Int(typed), (-9999...9999).contains(points) else { return }
        rests[seat].written = points
    }

    private func save() {
        withAnimation(.snappy(duration: 0.25)) {
            store.change {
                if correcting { $0.correct(finisher: finisher?.seat, finish: hand.finish, rests: rests) }
                else { $0.close(finisher: finisher?.seat, finish: hand.finish, rests: rests) }
            }
        }
    }
}
