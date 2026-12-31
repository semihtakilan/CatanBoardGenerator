import Foundation

#if canImport(ImageIO)
import CryptoKit
import ImageIO

/// Photos as a party on a server keeps them: small, in two sizes, and named after
/// what is in them.
///
/// A photo is shrunk and written again from its pixels alone, so nothing a camera
/// adds to a file, where it was taken least of all, leaves the phone. The name is
/// taken from the bytes: the same photo has the same name everywhere, is kept once,
/// and a file never changes under its name, so a phone that has it need not ask again.
public enum PhotoCodec {
    public enum Format: String, Sendable, CaseIterable {
        /// Half the bytes of the JPEG the app kept before. Phones read it from iOS 11
        /// and Android 9 on.
        case heic
        /// For a device that cannot write the other one.
        case jpeg

        public var fileExtension: String { self == .heic ? "heic" : "jpg" }
        public var contentType: String { self == .heic ? "image/heic" : "image/jpeg" }
        var type: CFString { (self == .heic ? "public.heic" : "public.jpeg") as CFString }

        /// How hard a photo is pressed, tried in this order until it fits `largestFile`.
        /// Measured on pictures 1600 px long: at 0.6 this format takes half the bytes
        /// of a JPEG at 0.82, the app's old setting, and loses about 1 dB against it;
        /// a grainy picture from a dim room comes out at a third. At 0.7 the two
        /// measure the same and it saves a third.
        var qualities: [Double] { self == .heic ? [0.6, 0.45, 0.3] : [0.82, 0.7, 0.55] }

        /// What a file of this name is, by its ending.
        public init?(fileName: String) {
            guard let found = Format.allCases.first(where: { fileName.lowercased().hasSuffix("." + $0.fileExtension) }) else { return nil }
            self = found
        }
    }

    public struct Photo: Equatable, Sendable {
        public let data: Data
        public let format: Format
        public let width: Int
        public let height: Int

        /// The name it is stored under.
        public var name: String { PhotoCodec.name(of: data, format) }
    }

    /// The two sizes of a memory's photo: the whole picture, and the small one a list shows.
    public struct Pair: Equatable, Sendable {
        public let full: Photo
        public let thumb: Photo
    }

    /// The long side of the whole picture: what the app has always kept.
    public static let fullSide = 1600
    /// A list's row is drawn from this, without fetching the whole picture.
    public static let thumbSide = 400
    /// A player's or a profile's face.
    public static let faceSide = 256
    /// No file is larger than this: the storage refuses it.
    public static let largestFile = 1_048_576

    public static func pair(from source: Data) -> Pair? {
        guard let full = photo(from: source, side: fullSide), let thumb = photo(from: source, side: thumbSide) else { return nil }
        return Pair(full: full, thumb: thumb)
    }

    public static func face(from source: Data) -> Photo? {
        photo(from: source, side: faceSide)
    }

    /// The picture in `source`, no longer than `side` on its long side and never made
    /// larger than it is, turned the way it was taken. Nil when `source` is no picture.
    ///
    /// A picture that will not fit `largestFile` however hard it is pressed comes out
    /// smaller instead: a memory keeps a smaller photo rather than none.
    public static func photo(from source: Data, side: Int, formats: [Format] = Format.allCases) -> Photo? {
        guard side > 0 else { return nil }
        for format in formats {
            var side = side
            while side >= 64, let image = shrunk(source, side: side) {
                for quality in format.qualities {
                    // A device that cannot write this format tries the next one.
                    guard let data = written(image, as: format, quality: quality) else { side = 0; break }
                    if data.count <= largestFile { return Photo(data: data, format: format, width: image.width, height: image.height) }
                }
                side = side * 3 / 4
            }
        }
        return nil
    }

    /// The first 32 hex digits of the bytes' SHA-256, and the format's ending.
    public static func name(of data: Data, _ format: Format) -> String {
        let digest = SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined()
        return digest + "." + format.fileExtension
    }

    /// Whether the bytes are what a file of this name must hold.
    public static func matches(_ data: Data, name: String) -> Bool {
        guard let format = Format(fileName: name) else { return false }
        return self.name(of: data, format) == name
    }

    static func shrunk(_ source: Data, side: Int) -> CGImage? {
        guard side > 0, let reader = CGImageSourceCreateWithData(source as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(reader) > 0 else { return nil }
        // Read at the size wanted, so a camera's whole picture is never held in memory.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(reader, 0, options as CFDictionary)
    }

    static func written(_ image: CGImage, as format: Format, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(data, format.type, 1, nil) else { return nil }
        // Only the pixels and how hard to press them: nothing of the file they came from.
        CGImageDestinationAddImage(writer, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(writer), data.length > 0 else { return nil }
        return data as Data
    }
}
#endif
