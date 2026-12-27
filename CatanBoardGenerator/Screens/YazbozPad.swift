import SwiftUI
import SwiftData
import BoardCore

/// The pad on the table: a column for each player or pair with the total on top, a line for
/// each hand, and the keys always at hand. Nothing opens over it while a hand is written.
struct YazbozPad: View {
    let game: Yazboz.Game
    @Binding var variant: Yazboz.Kind

    @EnvironmentObject private var store: YazbozStore
    @Query(sort: \Player.createdAt) private var players: [Player]
    /// The place being written: a line already there, or the open one when `line` is nil.
    @State private var place: Place?
    /// What was typed there and is not on the pad yet.
    @State private var typed = ""
    /// What the next finish takes off the others.
    @State private var loss = Yazboz.losses[0]
    /// The next tap on a name is for the indicator, not for a finish.
    @State private var showing = false
    /// The next tap on a name writes a penalty.
    @State private var penalizing = false
    @State private var askEnd = false

    private struct Place: Hashable {
        var line: Int?
        var column: Int
    }

    private var isOkey: Bool { game.kind == .okey }

    /// Where the next number goes. In Okey only a number that is put right has a place.
    private var current: Place? {
        if let place { return place }
        return isOkey ? nil : Place(line: nil, column: game.open.firstIndex { $0 == nil } ?? 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            head
            lines
            pad
        }
        .foregroundStyle(Theme.text)
        .background(Theme.bg.ignoresSafeArea())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .navigationTitle(Text(verbatim: variant.game.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(verbatim: variant.game.name).display(17, .semibold).foregroundStyle(Theme.text)
            }
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .staysAwake()
        .sensoryFeedback(.selection, trigger: game)
        .alert("Throw the pad away?", isPresented: $askEnd) {
            Button("Throw away", role: .destructive) { store.tearOff(variant) }
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The points so far are not saved.")
        }
    }

    private var menu: some View {
        Menu {
            Button(action: finish) {
                MenuLabel("Finish here and see who won", icon: .crown)
            }
            .disabled(game.isEmpty && typed.isEmpty)
            ForEach(Yazboz.Kind.allCases.filter { $0 != variant }, id: \.self) { other in
                Button {
                    commit()
                    variant = other
                } label: {
                    MenuLabel("Go to \(other.game.name)", icon: .forward)
                }
            }
            Button(role: .destructive) {
                askEnd = true
            } label: {
                MenuLabel("Throw the pad away", icon: .cross)
            }
        } label: {
            PrintIcon(.dots, size: 22)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Game options")
    }

    // MARK: The paper

    private static let lead: CGFloat = 26

    /// Names and totals, in sight however long the pad gets.
    private var head: some View {
        let totals = game.totals, leading = game.leading, photos = players.photos
        return HStack(alignment: .bottom, spacing: 0) {
            Color.clear.frame(width: Self.lead, height: 1)
            ForEach(0..<game.columns, id: \.self) { column in
                let names = game.names(column), leads = leading.contains(column)
                VStack(spacing: 3) {
                    HStack(spacing: -8) {
                        ForEach(names, id: \.self) { Avatar(name: $0, photo: photos[$0], size: 34, highlighted: leads) }
                    }
                    Text(verbatim: names.joined(separator: " + "))
                        .type(13, .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(verbatim: "\(totals[column])")
                        .display(26)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(leads ? Theme.accent : Theme.text)
                        .contentTransition(.numericText())
                        .animation(.snappy(duration: 0.2), value: totals[column])
                }
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: names.joined(separator: " + ") + ": ") + Text("\(totals[column]) points"))
                .accessibilityIdentifier("total.\(column)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.cardLine).frame(height: 2).padding(.horizontal, 14) }
    }

    private var lines: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    let numbers = handNumbers
                    ForEach(game.lines.indices, id: \.self) { index in
                        row(game.lines[index].points, line: index, title: numbers[index])
                    }
                    if !isOkey { row(game.open, line: nil, title: "\(game.handNumber)") }
                    Color.clear.frame(height: 6).id("end")
                }
                .padding(.horizontal, 14)
                if isOkey && game.lines.isEmpty {
                    Text("Who finished? Tap the name below; the others lose their points.")
                        .type(15)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(28)
                }
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: game.lines.count) { withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo("end", anchor: .bottom) } }
        }
        .frame(maxHeight: .infinity)
        // The rules of the paper between the columns, all the way down.
        .background {
            HStack(spacing: 0) {
                Color.clear.frame(width: Self.lead)
                ForEach(0..<game.columns, id: \.self) { _ in
                    Rectangle().fill(Theme.line).frame(width: 1).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 14)
            // Nothing is said yet, and nothing is drawn through the words that say what to do.
            .opacity(isOkey && game.lines.isEmpty ? 0 : 1)
        }
        .background(Theme.card)
    }

    /// "1", "2"; nothing before a line that is not a hand.
    private var handNumbers: [String] {
        var hand = 0
        return game.lines.map { line in
            if line.aside { return "" }
            hand += 1
            return "\(hand)"
        }
    }

    private func row(_ points: [Int?], line: Int?, title: String) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: title)
                .type(12, .semibold)
                .foregroundStyle(Theme.muted)
                .frame(width: Self.lead, alignment: .leading)
            ForEach(points.indices, id: \.self) { column in
                cell(points[column], at: Place(line: line, column: column), hand: title)
            }
        }
        .frame(minHeight: 42)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func cell(_ points: Int?, at spot: Place, hand: String) -> some View {
        let here = current == spot, writing = here && !typed.isEmpty
        let shown = writing ? typed : points.map { $0 == 0 ? "–" : "\($0)" } ?? ""
        return Button {
            commit()
            penalizing = false
            place = spot
        } label: {
            Text(verbatim: shown.replacingOccurrences(of: "-", with: "−"))
                .type(18, .semibold)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(writing ? Theme.accent : points == 0 ? Theme.muted : Theme.text)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background {
                    if here {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.selected)
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2))
                            .padding(2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: game.names(spot.column).joined(separator: " + ") + (hand.isEmpty ? "" : ", \(hand)")))
        .accessibilityValue(Text(verbatim: writing ? typed : points.map(String.init) ?? ""))
        .accessibilityAddTraits(here ? .isSelected : [])
        .accessibilityIdentifier("cell.\(spot.line.map(String.init) ?? "open").\(spot.column)")
    }

    // MARK: The keys

    private var pad: some View {
        VStack(spacing: 8) {
            if game.ranOut && place == nil {
                Button("See who won", action: finish)
                    .buttonStyle(PrimaryButtonStyle())
            }
            if current == nil { finishers } else { numbers }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.bg.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.cardLine).frame(height: 2) }
    }

    /// Okey: what it costs the others, then who finished. The second tap writes the hand.
    private var finishers: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                ForEach(Yazboz.losses, id: \.self) { value in
                    key("−\(value)", id: "loss.\(value)", on: !showing && loss == value) { loss = value; showing = false }
                }
                key(String(localized: "Indicator −\(Yazboz.shown)"), id: "loss.shown", on: showing, small: true, lines: 2) { showing.toggle() }
                undoKey.frame(maxWidth: 52)
            }
            Text(showing ? "Who showed the indicator?" : "Who finished?")
                .type(13, .semibold)
                .foregroundStyle(Theme.muted)
            names { column in
                store.edit(variant) { $0.take(showing ? Yazboz.shown : loss, for: column, aside: showing) }
                // The next hand is most likely an ordinary one.
                loss = Yazboz.losses[0]
                showing = false
            }
        }
    }

    /// The columns by name, to tap one.
    private func names(_ pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 7) {
            ForEach(0..<game.columns, id: \.self) { column in
                key(game.names(column).joined(separator: "\n"), id: "name.\(column)", tall: true, small: true) { pick(column) }
            }
        }
    }

    private var numbers: some View {
        VStack(spacing: 7) {
            if !isOkey {
                HStack(spacing: 7) {
                    ForEach(Yazboz.usual, id: \.self) { value in
                        key("\(value)".replacingOccurrences(of: "-", with: "−"), id: "usual.\(value)", small: true) { usual(value) }
                    }
                    key(String(localized: "Penalty"), id: "penalty", on: penalizing, small: true) { commit(); penalizing.toggle() }
                }
            }
            if penalizing {
                Text("Who gets +\(Yazboz.penalty)?")
                    .type(13, .semibold)
                    .foregroundStyle(Theme.muted)
                names { column in
                    store.edit(variant) { $0.penalize(column) }
                    penalizing = false
                }
            } else {
                HStack(spacing: 7) {
                    digit(1); digit(2); digit(3)
                    key("⌫", id: "key.delete") { if typed.isEmpty { rub() } else { typed.removeLast() } }
                        .accessibilityLabel("Delete")
                }
                HStack(spacing: 7) {
                    digit(4); digit(5); digit(6)
                    key("+", id: "key.plus") { sign("+") }
                }
                HStack(spacing: 7) {
                    digit(7); digit(8); digit(9)
                    key("−", id: "key.minus") { sign("-") }
                }
                HStack(spacing: 7) {
                    undoKey
                    digit(0)
                    Button(action: next) {
                        PrintIcon(.forward, size: 20)
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(PrintPlate(face: Theme.accent, side: Theme.accentDeep, depth: 3, radius: 11, line: 1.7, seed: 12))
                            .padding(.bottom, 3)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Next")
                    .accessibilityIdentifier("key.next")
                    // As wide as two keys and the gap between them.
                    .containerRelativeFrame(.horizontal) { width, _ in (width - 28 - 21) / 2 + 7 }
                }
            }
        }
    }

    private var undoKey: some View {
        Button {
            if !typed.isEmpty { typed = "" } else { place = nil; store.edit(variant) { $0.undo() } }
        } label: {
            face(on: false, tall: false) { PrintIcon(.undo, size: 19) }
        }
        .buttonStyle(PressStyle())
        .disabled(!game.canUndo && typed.isEmpty)
        .opacity(game.canUndo || !typed.isEmpty ? 1 : 0.45)
        .accessibilityLabel("Undo")
        .accessibilityIdentifier("key.undo")
    }

    private func digit(_ number: Int) -> some View {
        key("\(number)", id: "key.\(number)") {
            // Four digits in one number are plenty.
            if typed.reversed().prefix(while: \.isNumber).count < 4 && typed.count < 14 { typed += "\(number)" }
        }
    }

    private func key(_ title: String, id: String, on: Bool = false, tall: Bool = false, small: Bool = false, lines: Int = 1, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            face(on: on, tall: tall) {
                Text(verbatim: title)
                    .type(lines > 1 ? 13 : small ? 15 : 20, .semibold)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .lineLimit(tall ? 2 : lines)
                    .minimumScaleFactor(0.6)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func face<Label: View>(on: Bool, tall: Bool, @ViewBuilder label: () -> Label) -> some View {
        label()
            .foregroundStyle(on ? Theme.onStrong : Theme.text)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: tall ? 58 : 44)
            .background(PrintPlate(face: on ? Theme.strong : Theme.card, side: on ? nil : Theme.edge, depth: on ? 0 : 3, radius: 11, line: 1.7, ink: Theme.cardLine, seed: 9))
            .offset(y: on ? 3 : 0)
            .padding(.bottom, 3)
            .contentShape(Rectangle())
    }

    // MARK: Writing

    /// Puts what was typed on the pad.
    private func commit() {
        guard let spot = current, var points = Yazboz.sum(typed) else { typed = ""; return }
        // Every number in Okey is taken off, so nobody writes the minus.
        if isOkey, typed.allSatisfy(\.isNumber) { points = -points }
        typed = ""
        place = nil
        store.edit(variant) { $0.write(points, line: spot.line, column: spot.column) }
    }

    /// On to the next place. One passed over in the open line gets a dash: nothing to write.
    private func next() {
        guard let spot = current else { return }
        if Yazboz.sum(typed) == nil, spot.line == nil, game.open[spot.column] == nil { typed = "0" }
        commit()
        place = nil
    }

    /// A number written most hands goes in with one tap; after a plus it joins the sum. Partners
    /// may still have something to add, so their column waits for the next.
    private func usual(_ value: Int) {
        if typed.last == "+" || typed.last == "-" {
            typed.removeLast()
            typed += value < 0 ? "\(value)" : "+\(value)"
        } else {
            typed = "\(value)"
        }
        if !game.partners { next() }
    }

    private func sign(_ mark: String) {
        if typed.last == "+" || typed.last == "-" { typed.removeLast() }
        // A plus on a number already written adds to it.
        if mark == "+", typed.isEmpty, let spot = current {
            let there = spot.line.map { game.lines[$0].points[spot.column] } ?? game.open[spot.column]
            if let there, there != 0 { typed = "\(there)" }
        }
        if mark == "-" || !typed.isEmpty { typed += mark }
    }

    /// Rubs out the number at the place that was tapped.
    private func rub() {
        guard let place else { return }
        store.edit(variant) { $0.write(nil, line: place.line, column: place.column) }
    }

    private func finish() {
        commit()
        withAnimation(.snappy(duration: 0.25)) { store.edit(variant) { $0.finish() } }
    }
}
