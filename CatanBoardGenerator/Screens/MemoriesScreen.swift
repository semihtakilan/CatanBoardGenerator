import SwiftUI
import SwiftData
import ImageIO
import BoardCore

/// The picture at the top of a memory: its photo, else its scores or its island, else a crown.
struct MemoryVisual: View {
    let memory: GameMemory
    var miniPadding: CGFloat = 14
    /// Large pictures show the island with its real pieces; small ones a plain map.
    var detailed = false
    /// How large a photo is needed: it is read from the file at that size, not in full.
    var pixels: CGFloat = 1500

    @EnvironmentObject private var app: AppState

    var body: some View {
        if let data = memory.photo, let image = Snapshots.image(of: memory, data, pixels: pixels) {
            Color.clear
                .overlay(Image(uiImage: image).resizable().scaledToFill())
                .clipped()
                .accessibilityLabel("Game photo")
        } else if let scores = memory.scores {
            ScoreVisual(scores: scores)
        } else if let board = memory.board {
            if detailed {
                BoardPicture(island: IslandStore.shared.island(for: board), look: app.look)
                    .padding(.vertical, 6)
                    .background(Theme.well)
                    .clipped()
                    .accessibilityHidden(true)
            } else {
                MiniBoard(config: board, padding: miniPadding)
            }
        } else {
            // Nothing to show of the night itself: the game's mark where it has one.
            ZStack {
                Theme.well
                if let mark = memory.kind.mark {
                    Image(mark)
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .foregroundStyle(Theme.edge)
                        .frame(maxWidth: 96, maxHeight: 96)
                        .padding(10)
                } else {
                    PrintIcon(.dice, size: 46)
                        .foregroundStyle(Theme.edge)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Photos read at the size they are shown, and kept while there is room: the lines hold
/// many of them, and a photo in full is far larger than its print.
private enum Snapshots {
    private static let kept = NSCache<NSString, UIImage>()

    static func image(of memory: GameMemory, _ data: Data, pixels: CGFloat) -> UIImage? {
        let key = "\(memory.persistentModelID.hashValue)-\(data.count)-\(Int(pixels))" as NSString
        if let ready = kept.object(forKey: key) { return ready }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return UIImage(data: data) }
        let image = UIImage(cgImage: small)
        kept.setObject(image, forKey: key)
        return image
    }
}

/// "Winner · Deniz". It sits on pictures, so it is the same in both appearances.
struct WinnerBadge: View {
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            Crown(size: 15, color: Theme.moon)
            Text("Winner · \(name)")
                .type(13, .bold)
                .onPicture()
                .lineLimit(1)
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(PrintPlate(face: Theme.chocolate, radius: 10, line: 1.6, ink: Color(hex: 0x1E120B), seed: 91))
    }
}

/// "Memories": the game nights, pegged to lines between two trees. The newest hangs alone and
/// large at the top; below it every memory keeps the place it was once given.
struct MemoriesScreen: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\GameMemory.date, order: .reverse), SortDescriptor(\GameMemory.createdAt, order: .reverse)])
    private var memories: [GameMemory]
    @Query private var comments: [MemoryComment]
    @Query(sort: \Player.createdAt) private var players: [Player]
    @State private var showForm = false
    /// Which game's memories are looked at: all of them, or one's.
    @State private var looked = GameFilter.all

    /// On a screen 390 points wide: the newest memory's rope, the first of the lines below
    /// it, and the bare rope over the ground when there are none.
    private static let newestRope: CGFloat = 132
    private static let firstLine: CGFloat = 436
    private static let gap: CGFloat = 4

    var body: some View {
        // A hidden member's memories are not shown here, nor counted anywhere.
        let shown = party.visible(memories)
        // The choice is only offered once there is something to look through.
        let kinds = GameKind.inOrder(Set(shown.map(\.kind)))
        let mixed = kinds.count > 1 && shown.count > 3
        // A game whose last memory was deleted is no longer there to look at.
        let filter = mixed && GameFilter.choices(kinds).contains(looked) ? looked : .all
        return WorldPage(title: Text("Memories")) { room in
            let unit = room.width / 390
            if shown.isEmpty {
                empty(unit)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    about
                    if mixed {
                        GameChips(options: GameFilter.choices(kinds).map { (value: $0, title: $0.title, sign: $0.sign, slug: $0.slug) },
                                  selection: Binding(get: { filter }, set: { looked = $0 }))
                            .padding(.horizontal, 20)
                    }
                }
                // The treetops stand up behind it.
                .zIndex(1)
                grove(shown, filter, unit)
                    // Its first rope hangs low enough to leave room for the words above.
                    .padding(.top, -20)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showForm = true
                } label: {
                    PrintIcon(.plus, size: 20)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Add a new memory")
            }
        }
        .sheet(isPresented: $showForm) {
            // Looking at one game's memories, a new one is most likely about that game. Should it
            // be about another, all are shown again: what was just saved must be there to see.
            MemoryFormView(offeredBoard: app.island, game: filter.game) { memory in
                if !looked.counts(memory) { looked = .all }
            }
        }
    }

    private var about: some View {
        Text("Each game's photo and winner.")
            .type(15)
            .onPicture()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(Theme.soft)
            .padding(.horizontal, 20)
    }

    // MARK: No memories yet

    private func empty(_ unit: CGFloat) -> some View {
        let end = Self.firstLine + Self.gap
        return ZStack(alignment: .topLeading) {
            TwoTrees(lines: [], end: end, unit: unit)
            about
            TreetopRope(unit: unit)
                .offset(y: Self.newestRope * unit)
            ForEach(Array([172, 195, 218].enumerated()), id: \.offset) { number, x in
                Peg(rope: .main, x: CGFloat(x), height: 44, number: number, unit: unit)
                    .offset(y: Self.newestRope * unit)
            }
            BareRope(unit: unit)
                .offset(y: end * unit)
            VStack(spacing: 7) {
                Text("No memories yet")
                    .display(25)
                Text("When the first game ends, add its winner, photo and story here.")
                    .type(15, .medium)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Add the first memory") { showForm = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 210)
                    .padding(.top, 9)
            }
            .foregroundStyle(Theme.text)
            .frame(width: 262 * unit)
            .offset(x: 64 * unit, y: 266 * unit)
        }
        .frame(width: 390 * unit, height: (end + TwoTrees.ground) * unit, alignment: .topLeading)
    }

    // MARK: The lines

    /// Looking at one game only, its newest memory hangs at the top and its others where they
    /// always do, with lanterns in the places between.
    private func grove(_ shown: [GameMemory], _ filter: GameFilter, _ unit: CGFloat) -> some View {
        // How many comments each memory has.
        let counts = party.visible(comments).reduce(into: [String: Int]()) { $0[$1.memoryID, default: 0] += 1 }
        // The older ones hang from the oldest up, each on the hook it was given.
        let older = Array(shown.dropFirst().reversed())
        let onLines = Set(older.map(\.persistentModelID))
        let hooks = Lines.hooks(kept: older.map(\.hook), taken: Set(memories.filter { !onLines.contains($0.persistentModelID) }.compactMap(\.hook)))
        let newest = shown.first(where: filter.counts)
        let hanging = Dictionary(uniqueKeysWithValues: zip(hooks, older).filter { filter.counts($0.1) && $0.1 !== newest })
        let lines = Lines.lines(for: Array(hanging.keys))
        var heights: [CGFloat] = [], end = Self.firstLine
        // A line says its year where that is not the year of what hangs above it.
        var years: [Int: Int] = [:], year = newest?.year
        for line in lines {
            heights.append(end)
            end += LinePlan(line).pitch
            let own = line.hooks.compactMap { $0.flatMap { hanging[$0]?.year } }.max()
            if let own, own != year { years[line.number] = own }
            year = own ?? year
        }
        end += Self.gap
        return LazyVStack(alignment: .leading, spacing: 0) {
            if let newest {
                NewestOnRope(memory: newest, mark: mark(newest, counts),
                             author: party.inParty && newest.isShared ? newest.author(among: players) : nil, unit: unit)
                    .offset(y: Self.newestRope * unit)
                    .frame(width: 390 * unit, height: Self.firstLine * unit, alignment: .topLeading)
            }
            ForEach(lines, id: \.number) { line in
                HangingLine(plan: LinePlan(line), memories: hanging, marks: { mark($0, counts) }, year: years[line.number], unit: unit)
            }
            BareRope(unit: unit)
                .offset(y: Self.gap * unit)
                .frame(width: 390 * unit, height: (Self.gap + TwoTrees.ground) * unit, alignment: .topLeading)
        }
        .background(alignment: .topLeading) { TwoTrees(lines: heights, end: end, unit: unit) }
        // A place given is written down, so that it is the same next time.
        .onChange(of: hooks, initial: true) {
            let given = zip(older, hooks).filter { $0.0.hook != $0.1 }
            guard !given.isEmpty else { return }
            for (memory, hook) in given { memory.hook = hook }
            try? context.save()
        }
    }

    /// In a party every memory says whose it is: the party's, with its comments, or
    /// this phone's own. Outside one, only memories that kept comments are marked.
    private func mark(_ memory: GameMemory, _ counts: [String: Int]) -> MemoryMark? {
        let count = memory.uuid.flatMap { counts[$0] } ?? 0
        if party.inParty { return MemoryMark(shared: memory.isShared, comments: count) }
        return nil
    }
}

/// What a memory's card says about the party.
struct MemoryMark: Equatable {
    let shared: Bool
    let comments: Int

    /// For VoiceOver, after the card's own words.
    var spoken: String {
        var parts = [shared ? String(localized: "shared with the party") : String(localized: "only on this phone")]
        if comments > 0 { parts.append(String(localized: "\(comments) comments")) }
        return parts.joined(separator: ", ")
    }
}

/// How a line is hung: its rope, how far down the next one is, and where on it the
/// memories go, left to right.
private struct LinePlan {
    let line: Lines.Line
    let rope: Rope
    let pitch: CGFloat
    let size: PrintedPhoto.Size
    let places: [CGFloat]

    init(_ line: Lines.Line) {
        self.line = line
        switch line.size {
        case 1:
            rope = line.leansLeft ? .oneLeft : .oneRight
            pitch = 236
            size = .one
            places = [line.leansLeft ? 139 : 251]
        case 2:
            rope = .two
            pitch = 216
            size = .two
            places = [117, 275]
        default:
            rope = .three
            pitch = 194
            size = .three
            places = [92, 195, 298]
        }
    }
}

/// The rope that comes out of one treetop and goes into the other.
private struct TreetopRope: View {
    let unit: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            RopeLine(rope: .main, unit: unit, tied: false)
            leaves("WorldLeavesLeft", x: 1, y: -30, height: 70.8)
            leaves("WorldLeavesRight", x: 311.6, y: -32, height: 69.9)
        }
        .frame(width: 390 * unit, height: 1, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func leaves(_ picture: String, x: CGFloat, y: CGFloat, height: CGFloat) -> some View {
        Image(picture)
            .resizable()
            .interpolation(.high)
            .frame(width: 77.4 * unit, height: height * unit)
            .shadow(color: Color(hex: 0x140A04, opacity: 0.45), radius: 2, y: 2)
            .offset(x: x * unit, y: y * unit)
    }
}

/// The lowest rope, over the ground: three lanterns and nothing else.
private struct BareRope: View {
    let unit: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            RopeLine(rope: .bare, unit: unit)
            Lantern(rope: .bare, x: 120, width: 30, unit: unit)
            Lantern(rope: .bare, x: 195, width: 30, drop: 10, unit: unit)
            Lantern(rope: .bare, x: 270, width: 30, unit: unit)
        }
        .frame(width: 390 * unit, height: 1, alignment: .topLeading)
    }
}

/// The newest memory, on the rope between the treetops.
private struct NewestOnRope: View {
    let memory: GameMemory
    var mark: MemoryMark?
    /// Who added it, for a memory the party shares.
    var author: String?
    let unit: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            Pegged(memory: memory, size: .newest, mark: mark, author: author, rope: .main, x: 195, number: 0, unit: unit)
            TreetopRope(unit: unit)
            Pegged.pegs(size: .newest, rope: .main, x: 195, number: 0, unit: unit)
        }
        .frame(width: 390 * unit, height: 1, alignment: .topLeading)
    }
}

/// One line between the trunks, with its memories, and lanterns where there is none.
private struct HangingLine: View {
    let plan: LinePlan
    /// By hook.
    let memories: [Int: GameMemory]
    let marks: (GameMemory) -> MemoryMark?
    /// Said on the trunk where the year changes.
    var year: Int?
    let unit: CGFloat

    private struct Place: Identifiable {
        let id: Int
        let x: CGFloat
        let hook: Int?
    }

    private var places: [Place] {
        plan.places.indices.map { Place(id: $0, x: plan.places[$0], hook: plan.line.hooks[$0]) }
    }

    var body: some View {
        let years = places.compactMap { $0.hook.flatMap { memories[$0]?.year } }
        ZStack(alignment: .topLeading) {
            ForEach(places) { place in
                if let hook = place.hook, let memory = memories[hook] {
                    Pegged(memory: memory, size: plan.size, mark: marks(memory), dated: memory.year != years.max(), rope: plan.rope, x: place.x, number: hook + 1, unit: unit)
                }
            }
            RopeLine(rope: plan.rope, unit: unit)
            ForEach(places) { place in
                if let hook = place.hook, memories[hook] != nil {
                    Pegged.pegs(size: plan.size, rope: plan.rope, x: place.x, number: hook + 1, unit: unit)
                } else {
                    Lantern(rope: plan.rope, x: place.x, drop: place.x < 150 ? 0 : 16, unit: unit)
                }
            }
            if let year {
                YearPlate(year: year, unit: unit)
                    .offset(x: 1 * unit, y: 34 * unit)
            }
            // One memory leaves half the line free.
            if plan.line.size == 1 {
                Lantern(rope: plan.rope, x: plan.line.leansLeft ? 292 : 98, width: 42, drop: 14, unit: unit)
            }
        }
        .frame(width: 390 * unit, height: plan.pitch * unit, alignment: .topLeading)
    }
}

/// A small board nailed to the trunk: from here down it is this year.
private struct YearPlate: View {
    let year: Int
    let unit: CGFloat

    var body: some View {
        Text(verbatim: "\(year)")
            .font(.display(13 * unit))
            .foregroundStyle(Theme.ink)
            .frame(width: 41 * unit, height: 24 * unit)
            .background(PrintPlate(face: Color(light: 0xF3DDB0, dark: 0xCDB07C), side: Color(light: 0xB98B52, dark: 0x8A6436), depth: 2, radius: 5, line: 1.7, seed: 57))
            .rotationEffect(.degrees(-3))
            .shadow(color: Color(hex: 0x140A04, opacity: 0.4), radius: 2, y: 2)
            .accessibilityAddTraits(.isHeader)
    }
}

private extension GameMemory {
    var year: Int { Calendar.current.component(.year, from: date) }
}

/// A memory hanging from a rope: its paper follows the rope between its two pegs.
private struct Pegged: View {
    let memory: GameMemory
    let size: PrintedPhoto.Size
    var mark: MemoryMark?
    var author: String?
    /// From another year than the rest of its line: its date says so.
    var dated = false
    let rope: Rope
    let x: CGFloat
    /// Which one it is, so that no two hang quite alike and each always hangs the same.
    let number: Int
    let unit: CGFloat

    var body: some View {
        let left = x - size.grip / 2, right = x + size.grip / 2
        let fall = rope.sag(at: right) - rope.sag(at: left)
        let tilt = size.grip > 0
            ? atan2(fall, size.grip) * 180 / .pi
            : atan(rope.slope(at: x)) * 90 / .pi + [-1.6, 1.2, 1.9, -1.1][number % 4]
        NavigationLink(value: memory) {
            PrintedPhoto(memory: memory, size: size, mark: mark, author: author, dated: dated, unit: unit)
        }
        .buttonStyle(PressStyle())
        .accessibilityIdentifier("memory")
        .rotationEffect(.degrees(tilt), anchor: .top)
        .offset(x: (x - size.width / 2) * unit, y: ((rope.sag(at: left) + rope.sag(at: right)) / 2 - 6) * unit)
    }

    @ViewBuilder static func pegs(size: PrintedPhoto.Size, rope: Rope, x: CGFloat, number: Int, unit: CGFloat) -> some View {
        if size.grip > 0 {
            Peg(rope: rope, x: x - size.grip / 2, height: size.peg, number: number * 2, unit: unit)
            Peg(rope: rope, x: x + size.grip / 2, height: size.peg, number: number * 2 + 1, unit: unit)
        } else {
            Peg(rope: rope, x: x, height: size.peg, number: number * 2, unit: unit)
        }
    }
}

/// A memory as a printed photo: the picture, the game's stamp, and who won when.
private struct PrintedPhoto: View {
    enum Size {
        /// Alone at the top, and one, two or three on a line.
        case newest, one, two, three

        var width: CGFloat { [272, 190, 146, 97][index] }
        var picture: CGFloat { [172, 122, 100, 92][index] }
        /// The paper round the picture: at its sides, and above it, where the pegs hold.
        var margin: CGFloat { [10, 8, 7, 6][index] }
        var brow: CGFloat { [17, 14, 13, 12][index] }
        /// Between its two pegs; nothing for the ones that hang from a single peg.
        var grip: CGFloat { [194, 114, 78, 0][index] }
        var peg: CGFloat { [50, 42, 38, 35][index] }
        fileprivate var pixels: CGFloat { [1300, 900, 700, 480][index] }
        private var index: Int {
            switch self {
            case .newest: return 0
            case .one: return 1
            case .two: return 2
            case .three: return 3
            }
        }
    }

    let memory: GameMemory
    let size: Size
    var mark: MemoryMark?
    var author: String?
    var dated = false
    let unit: CGFloat

    var body: some View {
        let sheet = RoundedRectangle(cornerRadius: 3 * unit, style: .continuous)
        let paper = VStack(alignment: .leading, spacing: 0) {
            MemoryVisual(memory: memory, miniPadding: (size == .three ? 5 : 10) * unit, detailed: size == .newest || size == .one, pixels: size.pixels)
                .frame(width: (size.width - 2 * size.margin) * unit, height: size.picture * unit)
                .overlay(alignment: .topLeading) {
                    if let mark { ShareMark(shared: mark.shared, comments: mark.comments).padding(5 * unit) }
                }
                .overlay(alignment: .bottomTrailing) { stamp }
            caption
        }
        .padding(.top, size.brow * unit)
        .padding(.horizontal, size.margin * unit)
        .frame(width: size.width * unit, alignment: .leading)
        .foregroundStyle(Theme.text)
        .background(Theme.card, in: sheet)
        .overlay(sheet.strokeBorder(Color(light: 0xCDB994, dark: 0x6E5842), lineWidth: 1))
        // Made into one picture first, with a clear edge: turned, its lines stay smooth.
        .padding(1)
        .drawingGroup()
        .padding(-1)
        // As large as its place on the line allows; its own page follows the text size.
        .dynamicTypeSize(.large)
        .shadow(color: Color(light: 0x2B180A, dark: 0x000000).opacity(0.34), radius: 5 * unit, x: 2.5 * unit, y: 6 * unit)
        .contentShape(sheet)
        if size == .newest {
            paper
        } else {
            paper
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: memory.kind.name + ", ") + Text("\(memory.date.longDay), winner \(memory.winnerNames)") + Text(verbatim: mark.map { ", " + $0.spoken } ?? ""))
        }
    }

    @ViewBuilder private var stamp: some View {
        switch size {
        case .newest:
            GameStamp(kind: memory.kind).padding(6 * unit)
        case .one, .two:
            GameStamp(kind: memory.kind, small: true).offset(x: -4 * unit, y: 3 * unit)
        case .three:
            GameSignView(sign: memory.kind.stampSign, size: 10.5 * unit)
                .foregroundStyle(memory.kind.ink)
                .frame(width: 27 * unit, height: 27 * unit)
                .background(Theme.card, in: Circle())
                .overlay(Circle().strokeBorder(memory.kind.ink, lineWidth: 1.5))
                .rotationEffect(.degrees(-6))
                .offset(x: 3 * unit, y: 12 * unit)
        }
    }

    @ViewBuilder private var caption: some View {
        switch size {
        case .newest:
            VStack(alignment: .leading, spacing: 0) {
                Text(memory.displayTitle)
                    .font(.display(21.5 * unit))
                    .minimumScaleFactor(0.8)
                HStack(spacing: 5) {
                    // A title of its own does not say who won.
                    if !memory.title.isEmpty {
                        Crown(size: 13 * unit)
                        Text(memory.winnerNames)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.text)
                        Text(verbatim: "·")
                    }
                    Text(verbatim: memory.date.longDay)
                }
                .font(.system(size: 13 * unit, weight: .medium))
                .foregroundStyle(Theme.muted)
                .padding(.top, 1)
                if let line = author.map({ String(localized: "Added by \($0)") }) ?? (memory.note.isEmpty ? nil : memory.note) {
                    Text(verbatim: line)
                        .font(.system(size: 12.6 * unit))
                        .foregroundStyle(Theme.soft)
                        .padding(.top, 5 * unit)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 3 * unit)
            .padding(.top, 9 * unit)
            .padding(.bottom, 11 * unit)
        case .one, .two:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5 * unit) {
                    Crown(size: 13 * unit)
                    Text(memory.winnerNames)
                        .font(.system(size: 14.5 * unit, weight: .bold))
                }
                Text(verbatim: memory.date.longDay)
                    .font(.system(size: 12 * unit, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .padding(.horizontal, 1)
            .padding(.top, 6 * unit)
            .padding(.bottom, 9 * unit)
        case .three:
            VStack(alignment: .leading, spacing: 0) {
                Text(memory.winnerNames)
                    .font(.system(size: 13 * unit, weight: .bold))
                    .padding(.trailing, 22 * unit)
                Text(memory.date, format: dated ? .dateTime.day().month(.abbreviated).year() : .dateTime.day().month(.abbreviated))
                    .minimumScaleFactor(0.8)
                    .font(.system(size: 11 * unit, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .padding(.top, 5 * unit)
            .padding(.bottom, 8 * unit)
        }
    }
}

// MARK: Detail

struct MemoryDetailScreen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let memory: GameMemory

    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var party: PartyStore
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.createdAt) private var players: [Player]
    @Query(sort: \MemoryComment.createdAt) private var allComments: [MemoryComment]
    @State private var editing = false
    @State private var askDelete = false
    /// Set once delete is confirmed, so the screen stops reading the memory while it leaves.
    @State private var deleted = false
    /// Counts the comments written here, so the page can follow each one down.
    @State private var sent = 0
    private static let commentsEnd = "comments-end"
    /// A report or a hiding that waits to be confirmed.
    @State private var moderation: Moderation?

    /// Gone, or going: nothing of the memory is read any more.
    private var gone: Bool { deleted || memory.isDeleted }
    /// The party shares it: it can be commented on.
    private var live: Bool { !gone && party.inParty && memory.isShared }
    /// Only whoever added a shared memory changes or deletes it.
    private var mine: Bool { gone || party.canChange(memory) }
    /// Whoever added it was hidden while it was open: it leaves the screen.
    private var hiddenAway: Bool { !gone && !party.shows(memory) }

    var body: some View {
        Group {
            if gone || hiddenAway {
                Theme.bg
            } else {
                content
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if mine {
                    Button("Edit") { editing = true }
                        .disabled(deleted)
                } else if live && !hiddenAway {
                    // Another member's memory: it can be reported, and its author hidden.
                    Menu {
                        Button {
                            moderation = .report(report)
                        } label: {
                            MenuLabel("Report memory", icon: .talkAlert)
                        }
                        if let author = memory.authorID, party.canHide(author) {
                            Button {
                                moderation = .hide(member: author, name: memory.author(among: players) ?? "")
                            } label: {
                                MenuLabel("Hide this member", icon: .hidden)
                            }
                        }
                    } label: {
                        PrintIcon(.dots, size: 22)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Memory options")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if live && !hiddenAway { CommentBar(memory: memory) { sent += 1 } }
        }
        .onChange(of: hiddenAway) { _, hidden in
            if hidden { dismiss() }
        }
        .modifier(ModerationAlerts(pending: $moderation))
        // Deleted on another phone of the party while it was open here.
        .onChange(of: gone) { _, gone in
            if gone && !deleted { dismiss() }
        }
        .sheet(isPresented: $editing) {
            MemoryFormView(editing: memory, offeredBoard: app.island)
        }
        .alert("Delete this memory?", isPresented: $askDelete) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(live
                 ? "It is deleted for everyone in the party, with its photo, note and comments. This cannot be undone."
                 : "Its photo and note are deleted too, and it no longer counts in the players' statistics. This cannot be undone.")
        }
    }

    private var content: some View {
        let comments = party.visible(allComments.filter { $0.memoryID == memory.uuid })
        return ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MemoryVisual(memory: memory, miniPadding: 22, detailed: true)
                    .frame(height: 250)
                    .frame(maxWidth: .infinity)
                    .inkFrame()
                    .overlay(alignment: .bottomLeading) {
                        WinnerBadge(name: memory.winnerNames).padding(12)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        GameStamp(kind: memory.kind).padding(14)
                    }

                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: memory.date.longDay)
                        .type(13, .semibold)
                        .foregroundStyle(Theme.muted)
                    Text(memory.displayTitle)
                        .display(30)
                    if !memory.note.isEmpty {
                        Text(memory.note)
                            .type(15)
                            .lineSpacing(3)
                            .foregroundStyle(Theme.soft)
                    }
                    if party.inParty {
                        HStack(spacing: 7) {
                            PrintIcon(memory.isShared ? .people : .lock, size: 16)
                            Text(verbatim: sharing)
                        }
                            .type(13, .medium)
                            .foregroundStyle(Theme.muted)
                            .padding(.top, 2)
                    }
                }

                // Memories from before the app asked who played know only the winner, and
                // the badge on the picture already names them.
                if let scores = memory.scores {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Scores").sectionLabel()
                        ScoreRanking(scores: scores, photos: players.photos, winner: memory.winner)
                        if !scores.rounds.isEmpty {
                            Text(scores.rows != nil ? "Line by line" : memory.kind.playsHands ? "Hand by hand" : "Round by round").sectionLabel().padding(.top, 8)
                            ScoreTable(scores: scores, labels: scores.rowTitles)
                        }
                    }
                    .padding(.top, 4)
                } else if memory.players != nil && memory.table.count > 1 {
                    let photos = players.photos
                    VStack(alignment: .leading, spacing: 8) {
                        Text("At the table").sectionLabel()
                        LazyVGrid(columns: .faces(typeSize), spacing: 12) {
                            ForEach(memory.table, id: \.self) { name in
                                FaceCell(name: name, photo: photos[name], size: 52, crowned: memory.winners.contains(name))
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(memory.winners.contains(name) ? String(localized: "\(name), winner") : name)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                        .card()
                    }
                    .padding(.top, 4)
                }

                if let board = memory.board {
                    NavigationLink(value: Route.pastBoard(board, memory.date)) {
                        HStack(spacing: 12) {
                            MiniBoard(config: board, padding: 5)
                                .frame(width: 44, height: 44)
                                .inkFrame(radius: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("That night's board")
                                    .display(17)
                                Text(board.label)
                                    .type(12)
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            PrintIcon(.forward, size: 15)
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 14)
                        .padding(.vertical, 8)
                        .frame(minHeight: 64)
                        .card()
                    }
                    .buttonStyle(.plain)
                }

                // After the party the comments stay with the memory, to be read.
                if live || !comments.isEmpty {
                    CommentsSection(memory: memory, comments: comments, players: players, moderation: $moderation)
                        .padding(.top, 4)
                        .id(MemoryDetailScreen.commentsEnd)
                }

                if mine {
                    Button("Delete memory", role: .destructive) { askDelete = true }
                        .buttonStyle(WarnButtonStyle())
                        .padding(.top, 12)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        // A comment just written is shown, not left below the fold.
        .onChange(of: sent) {
            withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(MemoryDetailScreen.commentsEnd, anchor: .bottom) }
        }
        }
    }

    /// "Shared with the party · added by Deniz", or that it is this phone's own.
    private var sharing: String {
        guard memory.isShared else { return String(localized: "Only on this phone") }
        if memory.authorID != nil, memory.authorID == party.me { return String(localized: "Shared with the party · added by you") }
        if let author = memory.author(among: players), !author.isEmpty { return String(localized: "Shared with the party · added by \(author)") }
        return String(localized: "Shared with the party")
    }

    /// What a report of this memory says: its title and its note.
    private var report: PartyReport {
        PartyReport(kind: .memory, member: memory.authorID, name: memory.author(among: players) ?? "", date: memory.date,
                    text: [memory.displayTitle, memory.note].filter { !$0.isEmpty }.joined(separator: "\n"))
    }

    private func delete() {
        deleted = true
        dismiss()
        // Remove it once the screen has gone, so nothing on screen still shows it.
        let target = memory
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            party.deleting(target)
            context.delete(target)
            try? context.save()
        }
    }
}
