import SwiftUI
import PhotosUI

/// A player's face: their photo, or the first letter of their name.
struct Avatar: View {
    let name: String
    var photo: Data?
    var size: CGFloat = 34
    /// The wheat disc of a winner or a leader, for a face without a photo.
    var highlighted = false
    /// What VoiceOver calls the picture. Without one the face is decoration: the name
    /// beside it says who it is.
    var label: String?

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let image = AvatarImages.image(for: photo, pixels: size * displayScale) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(name.prefix(1)))
                    .font(.system(size: size * 0.41, weight: .bold))
                    // The wheat disc is pale in both appearances.
                    .foregroundStyle(highlighted ? Theme.ink : Theme.soft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(highlighted ? Theme.wheat : Theme.well)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.cardLine, lineWidth: size < 30 ? 1.2 : 1.8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? name)
        .accessibilityAddTraits(.isImage)
        .accessibilityHidden(label == nil)
    }
}

/// A face with the name under it, and the crown of a winner or a leader over it.
struct FaceCell: View {
    let name: String
    var photo: Data?
    var size: CGFloat = 52
    var crowned = false

    var body: some View {
        VStack(spacing: 6) {
            Avatar(name: name, photo: photo, size: size, highlighted: crowned)
                .overlay(Circle().strokeBorder(crowned ? Theme.crown : .clear, lineWidth: 2.5))
                .overlay(alignment: .top) {
                    if crowned { Crown(size: size * 0.36).offset(y: -size * 0.27) }
                }
            Text(name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        // Room for the crown above the face.
        .padding(.top, size * 0.2)
    }
}

extension Array where Element == Player {
    /// The roster's photos, by name.
    var photos: [String: Data] {
        reduce(into: [:]) { faces, player in
            if let photo = player.photo { faces[player.name] = photo }
        }
    }
}

/// Faces shrunk to the size they are shown at, kept while the app runs: a list of players
/// would otherwise decode every full photo on each redraw.
enum AvatarImages {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 150
        return cache
    }()

    static func image(for data: Data?, pixels: CGFloat) -> UIImage? {
        guard let data else { return nil }
        // A few sizes, not one per view.
        let side = (max(pixels, 1) / 96).rounded(.up) * 96
        let key = "\(data.count)-\(data.hashValue)-\(Int(side))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let full = UIImage(data: data) else { return nil }
        let short = min(full.size.width, full.size.height) * full.scale
        guard short > 0 else { return nil }
        let ratio = min(1, side / short)
        let target = CGSize(width: full.size.width * full.scale * ratio, height: full.size.height * full.scale * ratio)
        let image = ratio < 1 ? (full.preparingThumbnail(of: target) ?? full) : full
        cache.setObject(image, forKey: key)
        return image
    }
}

enum PhotoLoader {
    /// The picked photo, shrunk for storage. Large photos take a moment to fetch and
    /// shrink, so this stays off the screen's thread.
    static func data(from item: PhotosPickerItem, maxSide: CGFloat = 1600) async -> Data? {
        await Task.detached(priority: .userInitiated) { () -> Data? in
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return nil }
            return image.preparedForStorage(maxSide: maxSide)
        }.value
    }
}
