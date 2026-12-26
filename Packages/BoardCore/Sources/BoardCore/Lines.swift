import Foundation

/// Where each memory hangs on the lines between the two trees.
///
/// The lines are filled from the lowest up, in an order that never changes: two on the
/// first, one on the next, then three, and so on. A memory is given a hook once, and keeps
/// it: a new one takes the next free hook, and nothing below it moves. The newest memory
/// hangs apart, large, above all the lines, and gets its hook when the next one comes.
public enum Lines {
    /// How many hang on each line, from the lowest up; after the last it begins again.
    public static let pattern = [2, 1, 3, 2, 3, 1, 2, 3, 2, 1, 3, 2]

    /// One line, with a place for each hook from left to right.
    public struct Line: Equatable, Sendable {
        /// Which line it is, counted from the lowest there could be.
        public let number: Int
        /// The hook at each place, left to right; nil where nothing hangs.
        public let hooks: [Int?]
        /// A line for one memory: whether it hangs to the left. They take turns.
        public let leansLeft: Bool

        public var size: Int { hooks.count }
    }

    /// Gives a hook to every memory that has none. `kept` lists the hooks from the oldest
    /// memory to the newest; `taken` are those of memories that are not shown now.
    ///
    /// Hooks already given stay as they are. If two memories claim the same one, the older
    /// keeps it.
    public static func hooks(kept: [Int?], taken: Set<Int> = []) -> [Int] {
        var used = taken
        let settled = kept.map { hook -> Int? in
            guard let hook, hook >= 0, used.insert(hook).inserted else { return nil }
            return hook
        }
        var next = (used.max() ?? -1) + 1
        return settled.map { hook in
            if let hook { return hook }
            defer { next += 1 }
            return next
        }
    }

    /// The lines that have something on them, from the top one down. A line fills from its
    /// right end, so that the newer memory is always the one read first.
    public static func lines(for hooks: [Int]) -> [Line] {
        let wanted = Set(hooks.filter { $0 >= 0 })
        guard let last = wanted.max() else { return [] }
        var lines: [Line] = [], first = 0, number = 0, ones = 0
        while first <= last {
            let size = pattern[number % pattern.count]
            let places = (0..<size).reversed().map { place -> Int? in
                wanted.contains(first + place) ? first + place : nil
            }
            if places.contains(where: { $0 != nil }) {
                lines.append(Line(number: number, hooks: places, leansLeft: ones.isMultiple(of: 2)))
            }
            if size == 1 { ones += 1 }
            first += size
            number += 1
        }
        return lines.reversed()
    }
}
