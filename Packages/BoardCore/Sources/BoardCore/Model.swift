import Foundation

/// Which box is on the table.
public enum Pack: String, Codable, CaseIterable, Sendable {
    /// 3–4 players, 19 tiles.
    case base
    /// 5–6 player extension, 30 tiles.
    case ext
}

public enum Mode: String, Codable, CaseIterable, Sendable {
    case balanced
    case random
}

public enum Terrain: String, Codable, CaseIterable, Sendable {
    case forest, hills, pasture, fields, mountains, desert

    /// The five terrains that produce a resource, in the order the generator deals them.
    public static let resources: [Terrain] = [.forest, .hills, .pasture, .fields, .mountains]
}

public enum PortType: String, Codable, CaseIterable, Sendable {
    /// A 3:1 port.
    case any
    case forest, hills, pasture, fields, mountains

    public var terrain: Terrain? { Terrain(rawValue: rawValue) }
}

/// Everything that decides an island. The same config always produces the same island,
/// which is how a memory can show the board of its night again.
public struct IslandConfig: Codable, Hashable, Sendable {
    public var pack: Pack
    public var mode: Mode
    /// Keep equal resources from clumping. Only applies in balanced mode.
    public var avoidClusters: Bool
    /// Shuffle the ports too; otherwise they sit in the fixed order.
    public var shufflePorts: Bool
    /// Picks the island: the same seed always gives the same island.
    public var seed: Int

    public init(pack: Pack, mode: Mode, avoidClusters: Bool, shufflePorts: Bool, seed: Int) {
        self.pack = pack
        self.mode = mode
        self.avoidClusters = avoidClusters
        self.shufflePorts = shufflePorts
        self.seed = seed
    }
}

public struct Tile: Hashable, Sendable {
    public let terrain: Terrain
    /// 0 on the desert.
    public let number: Int
    /// The letter on the back of the number token ("A" … "R", or "A" … "Zc"). Empty on the desert.
    public let letter: String
    /// Which of the set's designs of this terrain to show (0, 1, 2 …). Only affects looks.
    public let variant: Int

    public init(terrain: Terrain, number: Int, letter: String, variant: Int) {
        self.terrain = terrain
        self.number = number
        self.letter = letter
        self.variant = variant
    }
}

/// One hex position. `cx`/`cy` are the centre; one tile is 1 wide (flat side to flat side)
/// and 1.1547 tall, y grows downwards.
public struct Cell: Hashable, Sendable {
    public let row: Int
    public let col: Int
    public let cx: Double
    public let cy: Double
}

public struct Point: Hashable, Sendable {
    public let x: Double
    public let y: Double
}

public struct Port: Hashable, Sendable {
    public let type: PortType
    /// Centre of the sea hex the port sits on.
    public let x: Double
    public let y: Double
    /// The land tile it serves.
    public let cell: Int
    /// Unit vector from the port towards that tile.
    public let dx: Double
    public let dy: Double
}

public struct BoardGeometry: Sendable {
    public let cells: [Cell]
    /// Index pairs of touching cells.
    public let adjacency: [(Int, Int)]
    /// Size of the land alone.
    public let width: Double
    public let height: Double
    /// Centres of the ring of sea hexes around the land, counter-clockwise as seen on the table.
    public let sea: [Point]
    /// The land's rings from the coast inwards, each counter-clockwise as seen on the table.
    public let rings: [[Int]]
    /// The six corner tiles a spiral can start from.
    public let corners: [Int]
}

public struct Metrics: Sendable {
    /// Touching 6/8 pairs. The spiral keeps this at zero.
    public let hot: Int
    /// Touching pairs with the same resource.
    public let sameResource: Int
    /// Probability dots per resource.
    public let pips: [Terrain: Int]
    public let totalPips: Int
    /// Total distance of the pip spread from a perfectly even one.
    public let deviation: Double
    /// Same-resource pairs that are unavoidable for this pack.
    public let allow: Int

    public var clumped: Bool { sameResource > allow + 1 }
}

public struct Island: Sendable {
    public let config: IslandConfig
    public let geometry: BoardGeometry
    /// One per `geometry.cells`, same order (row by row, left to right).
    public let tiles: [Tile]
    /// Every cell in the order the spiral visits it, starting at the corner where token A goes.
    public let spiral: [Int]
    /// The cells that carry a number token, in the tokens' alphabetical order.
    public let tokenCells: [Int]
    public let metrics: Metrics
    /// Balance, 31...99.
    public let score: Int
    public let ports: [Port]
}

/// The pieces in each box.
public enum Rules {
    public static func rows(_ pack: Pack) -> [Int] {
        pack == .base ? [3, 4, 5, 4, 3] : [3, 4, 5, 6, 5, 4, 3]
    }

    public static func count(_ terrain: Terrain, _ pack: Pack) -> Int {
        switch (terrain, pack) {
        case (.forest, .base), (.pasture, .base), (.fields, .base): return 4
        case (.hills, .base), (.mountains, .base): return 3
        case (.desert, .base): return 1
        case (.forest, .ext), (.pasture, .ext), (.fields, .ext): return 6
        case (.hills, .ext), (.mountains, .ext): return 5
        case (.desert, .ext): return 2
        }
    }

    /// The number tokens in alphabetical order: the first is token A, the second B, and so on.
    public static func numbers(_ pack: Pack) -> [Int] {
        pack == .base
            ? [5, 2, 6, 3, 8, 10, 9, 12, 11, 4, 8, 10, 9, 4, 5, 6, 3, 11]
            : [2, 5, 4, 6, 3, 9, 8, 11, 11, 10, 6, 3, 8, 4, 8, 10, 11, 12, 10, 5, 4, 9, 5, 9, 12, 3, 2, 6]
    }

    /// The letter on the token at this place in the alphabetical order: A … Z, then Za, Zb, Zc.
    public static func letter(_ index: Int) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXY")
        if index < alphabet.count { return String(alphabet[index]) }
        let tail = Array("abcdefgh")
        return "Z" + String(tail[min(index - alphabet.count, tail.count - 1)])
    }

    /// The port pieces, before shuffling.
    public static func ports(_ pack: Pack) -> [PortType] {
        pack == .base
            ? [.any, .any, .any, .any, .forest, .hills, .pasture, .fields, .mountains]
            : [.any, .any, .any, .any, .any, .forest, .hills, .pasture, .pasture, .fields, .mountains]
    }

    /// The port order used when ports are not shuffled.
    public static func fixedPorts(_ pack: Pack) -> [PortType] {
        pack == .base
            ? [.any, .fields, .mountains, .any, .pasture, .any, .any, .hills, .forest]
            : [.any, .pasture, .any, .mountains, .any, .fields, .any, .hills, .pasture, .any, .forest]
    }

    /// Probability dots on a number token.
    public static func pips(_ number: Int) -> Int {
        switch number {
        case 2, 12: return 1
        case 3, 11: return 2
        case 4, 10: return 3
        case 5, 9: return 4
        case 6, 8: return 5
        default: return 0
        }
    }
}
