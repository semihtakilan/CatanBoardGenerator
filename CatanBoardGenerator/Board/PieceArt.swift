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
/// Each also comes at twice the detail, with `_hd` after its name, for a board zoomed in
/// far enough to need it. Those are loaded only then and let go when the board fits again,
/// so the zoom costs memory only while it is used.
///
/// Classic look — flat cardboard-style tiles and sea painted for this app:
///
///     classic_tile_<terrain>
///     classic_sea                  painted water, repeated over the sea frame
///
/// Both looks — what a port trades, shown by the thing itself:
///
///     resource_<terrain>           logs, bricks, a sheep, a wheat sheaf, a rock
///
/// A piece whose image is missing is drawn in code instead, so the app keeps working.
enum PieceArt {
    private static var cache: [String: UIImage?] = [:]
    /// The `_hd` pictures in use, dropped by `dropFullDetail()` and under memory pressure.
    private static let fullDetail = NSCache<NSString, UIImage>()

    private static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        // `UIImage(named:)` only guesses the extension for PNGs.
        let image = UIImage(named: name) ?? UIImage(named: name + ".jpg") ?? UIImage(named: name + ".jpeg")
        cache[name] = image
        return image
    }

    /// A 3D piece's picture, sharp enough to cover `pixels` screen pixels across. The
    /// ordinary picture is used up to a little enlargement; past that, the `_hd` one.
    private static func piece(_ name: String, pixels: CGFloat) -> UIImage? {
        let ordinary = image(name)
        guard let ordinary, pixels > ordinary.size.width * ordinary.scale * 1.15 else { return ordinary }
        if let hit = fullDetail.object(forKey: name as NSString) { return hit }
        guard let url = Bundle.main.url(forResource: name + "_hd", withExtension: "png"),
              let sharp = UIImage(contentsOfFile: url.path) else { return ordinary }
        fullDetail.setObject(sharp, forKey: name as NSString, cost: Int(sharp.size.width * sharp.size.height * 4))
        return sharp
    }

    /// The thing a terrain's resource is known by, cut out of the owners' resource cards.
    static func resource(_ terrain: Terrain) -> UIImage? {
        image("resource_\(terrain.rawValue)")
    }

    /// Lets go of the `_hd` pictures, once the board no longer needs them.
    static func dropFullDetail() {
        fullDetail.removeAllObjects()
    }

    /// The printed set's tile designs, in the order of their image numbers.
    private static let designs: [Terrain: [String]] = [
        .forest: [String(localized: "Lumber camp"), String(localized: "Ancient tree"), String(localized: "Bandit camp"),
                  String(localized: "Druid circle"), String(localized: "Tree village"), String(localized: "Dark pinewood")],
        .hills: [String(localized: "Red canyon"), String(localized: "Rock arch"), String(localized: "Fairy chimneys"),
                 String(localized: "Brickyard"), String(localized: "Red cliff")],
        .fields: [String(localized: "Windmill"), String(localized: "Harvest day"), String(localized: "Threshing floor"),
                  String(localized: "Manor tower"), String(localized: "Dovecote"), String(localized: "Great oak")],
        .desert: [String(localized: "Sea of dunes"), String(localized: "Caravan")],
        .pasture: [String(localized: "Rolling hills"), String(localized: "Stone walls"), String(localized: "Ram rock"),
                   String(localized: "Herd trail"), String(localized: "Lone oak"), String(localized: "Shepherd")],
        .mountains: [String(localized: "Twin towers"), String(localized: "Mine"), String(localized: "Mountain gate"),
                     String(localized: "Dragon's lair"), String(localized: "Thousand needles")],
    ]

    private static func design(_ tile: Tile) -> Int {
        tile.variant % max(1, designs[tile.terrain]?.count ?? 1)
    }

    /// The name of the printed tile shown for this tile ("Ancient tree").
    static func designName(_ tile: Tile) -> String {
        designs[tile.terrain]?[design(tile)] ?? tile.terrain.info.name
    }

    /// `pixels`: how many screen pixels the picture covers across; 0 for a small one.
    static func tile(_ tile: Tile, _ look: Look, pixels: CGFloat = 0) -> UIImage? {
        switch look {
        case .set3d: return piece("set3d_tile_\(tile.terrain.rawValue)_\(design(tile) + 1)", pixels: pixels)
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
    static func token(_ number: Int, pixels: CGFloat = 0) -> UIImage? {
        piece("set3d_token_\(number)", pixels: pixels)
    }

    /// The printed port, turned so its wide side faces the land. `direction` counts
    /// sixths of a turn counter-clockwise from "land to the right".
    static func port(_ type: PortType, direction: Int, pixels: CGFloat = 0) -> UIImage? {
        piece("set3d_port_\(type.rawValue)_d\(((direction % 6) + 6) % 6)", pixels: pixels)
    }
}
