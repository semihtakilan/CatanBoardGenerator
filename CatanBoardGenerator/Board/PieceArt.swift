import UIKit
import BoardCore

/// Artwork for the pieces on the board, one set per look. The images live in
/// `CatanBoardGenerator/Pieces/`; see the README there for how they were made.
///
/// 3D look — pictures of the owners' own printed set, rendered from its print files:
///
///     set3d_tile_<terrain>_<n>     every tile design, sitting in its frame
///     set3d_token_<number>         the number tokens, seen from above
///     set3d_port_<type>_d<0…5>     the ports, turned to face each of the six directions
///
/// Classic look — flat cardboard-style tiles and sea painted for this app:
///
///     classic_tile_<terrain>
///     classic_sea                  painted water, repeated over the sea frame
///
/// A piece whose image is missing is drawn in code instead, so the app keeps working.
enum PieceArt {
    private static var cache: [String: UIImage?] = [:]

    private static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        // `UIImage(named:)` only guesses the extension for PNGs.
        let image = UIImage(named: name) ?? UIImage(named: name + ".jpg") ?? UIImage(named: name + ".jpeg")
        cache[name] = image
        return image
    }

    /// The printed set's tile designs, in the order of their image numbers.
    private static let designs: [Terrain: [String]] = [
        .forest: ["Oduncu kampı", "Kadim ağaç", "Haydut kampı", "Druid çemberi", "Ağaç köyü", "Karanlık çamlık"],
        .hills: ["Kızıl kanyon", "Kaya kemeri", "Peri bacaları", "Tuğla harmanı", "Kızıl uçurum"],
        .fields: ["Yel değirmeni", "Hasat günü", "Harman yeri", "Beylik kulesi", "Güvercinlik", "Ulu meşe"],
        .desert: ["Kumul denizi", "Kervan"],
        .pasture: ["Yumuşak tepeler", "Taş duvarlar", "Koç kayası", "Sürü yolu", "Yalnız meşe", "Çoban"],
        .mountains: ["İkiz kuleler", "Maden ocağı", "Dağ kapısı", "Ejder ini", "Bin iğne"],
    ]

    private static func design(_ tile: Tile) -> Int {
        tile.variant % max(1, designs[tile.terrain]?.count ?? 1)
    }

    /// The name of the printed tile shown for this tile ("Kadim ağaç").
    static func designName(_ tile: Tile) -> String {
        designs[tile.terrain]?[design(tile)] ?? tile.terrain.info.name
    }

    static func tile(_ tile: Tile, _ look: Look) -> UIImage? {
        switch look {
        case .set3d: return image("set3d_tile_\(tile.terrain.rawValue)_\(design(tile) + 1)")
        case .classic: return image("classic_tile_\(tile.terrain.rawValue)")
        }
    }

    /// A terrain's picture when no particular tile is meant.
    static func sample(_ terrain: Terrain, _ look: Look) -> UIImage? {
        tile(Tile(terrain: terrain, number: 0, letter: "", variant: 0), look)
    }

    /// The classic look's painted water: a square that repeats without a seam.
    static func classicSea() -> UIImage? {
        image("classic_sea")
    }

    /// The printed token. The classic look draws its tokens in code.
    static func token(_ number: Int) -> UIImage? {
        image("set3d_token_\(number)")
    }

    /// The printed port, turned so its wide side faces the land. `direction` counts
    /// sixths of a turn counter-clockwise from "land to the right".
    static func port(_ type: PortType, direction: Int) -> UIImage? {
        image("set3d_port_\(type.rawValue)_d\(((direction % 6) + 6) % 6)")
    }
}
