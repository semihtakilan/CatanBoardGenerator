#if canImport(ImageIO)
import CoreGraphics
import ImageIO
import XCTest
@testable import BoardCore

final class PhotoCodecTests: XCTestCase {
    // MARK: Pictures to try it on

    /// A picture with something in every corner, so a turn or a crop shows.
    /// `grain` is how far a pixel strays from its colour: 16 is a dim room, 128 is nothing but noise.
    private func picture(width: Int, height: Int, grain: Int = 0) -> CGImage {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        var seed: UInt64 = 42
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let noise = (Int(seed >> 56) - 128) * grain / 128
                bytes[i] = UInt8(clamping: x * 255 / max(width - 1, 1) + noise)
                bytes[i + 1] = UInt8(clamping: y * 255 / max(height - 1, 1) + noise)
                bytes[i + 2] = UInt8(clamping: 128 + noise)
                bytes[i + 3] = 255
            }
        }
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return context.makeImage()!
    }

    /// The picture as a camera's file, with whatever a camera would write beside it.
    private func file(_ image: CGImage, type: String = "public.jpeg", properties: [CFString: Any] = [:]) -> Data {
        let data = NSMutableData()
        let writer = CGImageDestinationCreateWithData(data, type as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return data as Data
    }

    private func properties(of data: Data) -> [CFString: Any] {
        let reader = CGImageSourceCreateWithData(data as CFData, nil)!
        return CGImageSourceCopyPropertiesAtIndex(reader, 0, nil) as? [CFString: Any] ?? [:]
    }

    private func size(of data: Data) -> [Int] {
        let found = properties(of: data)
        return [found[kCGImagePropertyPixelWidth] as? Int ?? 0, found[kCGImagePropertyPixelHeight] as? Int ?? 0]
    }

    // MARK: Sizes

    func testAPhotoIsShrunkToItsLongSide() throws {
        let photo = try XCTUnwrap(PhotoCodec.photo(from: file(picture(width: 3000, height: 2000)), side: 1600))
        XCTAssertEqual([photo.width, photo.height], [1600, 1067])
        XCTAssertEqual(size(of: photo.data), [1600, 1067])
    }

    func testATallPhotoIsShrunkByItsHeight() throws {
        let photo = try XCTUnwrap(PhotoCodec.photo(from: file(picture(width: 1000, height: 2500)), side: 400))
        XCTAssertEqual([photo.width, photo.height], [160, 400])
    }

    func testASmallPhotoIsNotMadeLarger() throws {
        let photo = try XCTUnwrap(PhotoCodec.photo(from: file(picture(width: 120, height: 80)), side: 1600))
        XCTAssertEqual([photo.width, photo.height], [120, 80])
    }

    func testAMemoryGetsTheWholePictureAndASmallOne() throws {
        let pair = try XCTUnwrap(PhotoCodec.pair(from: file(picture(width: 2400, height: 1800))))
        XCTAssertEqual([pair.full.width, pair.full.height], [1600, 1200])
        XCTAssertEqual([pair.thumb.width, pair.thumb.height], [400, 300])
        XCTAssertLessThan(pair.thumb.data.count, pair.full.data.count)
        XCTAssertNotEqual(pair.full.name, pair.thumb.name)
    }

    func testAFaceIsSmall() throws {
        let face = try XCTUnwrap(PhotoCodec.face(from: file(picture(width: 900, height: 900))))
        XCTAssertEqual([face.width, face.height], [256, 256])
    }

    func testAPhotoIsTurnedTheWayItWasTaken() throws {
        // A phone held upright writes a lying picture and a note to turn it.
        let lying = file(picture(width: 300, height: 200), properties: [kCGImagePropertyOrientation: 6])
        let photo = try XCTUnwrap(PhotoCodec.photo(from: lying, side: 1600))
        XCTAssertEqual([photo.width, photo.height], [200, 300])
        XCTAssertEqual(properties(of: photo.data)[kCGImagePropertyOrientation] as? Int ?? 1, 1)
    }

    // MARK: What leaves the phone

    func testWhereAPhotoWasTakenDoesNotLeaveThePhone() throws {
        let place: [CFString: Any] = [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLatitudeRef: "N",
                                      kCGImagePropertyGPSLongitude: 29.0, kCGImagePropertyGPSLongitudeRef: "E"]
        let camera: [CFString: Any] = [kCGImagePropertyTIFFMake: "Maker", kCGImagePropertyTIFFModel: "Phone"]
        let taken = file(picture(width: 800, height: 600), properties: [kCGImagePropertyGPSDictionary: place, kCGImagePropertyTIFFDictionary: camera])
        XCTAssertNotNil(properties(of: taken)[kCGImagePropertyGPSDictionary], "The picture to try it on must carry a place")

        for format in PhotoCodec.Format.allCases {
            let photo = try XCTUnwrap(PhotoCodec.photo(from: taken, side: 1600, formats: [format]))
            let kept = properties(of: photo.data)
            XCTAssertNil(kept[kCGImagePropertyGPSDictionary], "\(format)")
            XCTAssertNil((kept[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel], "\(format)")
        }
    }

    // MARK: Formats

    func testAPhotoIsWrittenAsHEIC() throws {
        let photo = try XCTUnwrap(PhotoCodec.photo(from: file(picture(width: 800, height: 600)), side: 1600))
        XCTAssertEqual(photo.format, .heic)
        XCTAssertEqual(CGImageSourceGetType(CGImageSourceCreateWithData(photo.data as CFData, nil)!) as String?, "public.heic")
    }

    func testADeviceWithoutHEICWritesJPEG() throws {
        let photo = try XCTUnwrap(PhotoCodec.photo(from: file(picture(width: 800, height: 600)), side: 1600, formats: [.jpeg]))
        XCTAssertEqual(photo.format, .jpeg)
        XCTAssertEqual(CGImageSourceGetType(CGImageSourceCreateWithData(photo.data as CFData, nil)!) as String?, "public.jpeg")
        XCTAssertTrue(photo.name.hasSuffix(".jpg"))
    }

    func testHEICIsSmallerThanTheJPEGTheAppKeptBefore() throws {
        let source = file(picture(width: 1600, height: 1200, grain: 16), type: "public.png")
        let heic = try XCTUnwrap(PhotoCodec.photo(from: source, side: 1600, formats: [.heic]))
        let jpeg = try XCTUnwrap(PhotoCodec.photo(from: source, side: 1600, formats: [.jpeg]))
        XCTAssertEqual([heic.width, jpeg.width], [1600, 1600])
        XCTAssertLessThan(heic.data.count, jpeg.data.count)
    }

    func testAnyPictureAPhoneReadsIsTaken() throws {
        for type in ["public.png", "public.jpeg", "public.heic", "public.tiff"] {
            XCTAssertNotNil(PhotoCodec.photo(from: file(picture(width: 640, height: 480), type: type), side: 400), type)
        }
    }

    func testWhatIsNoPictureGivesNothing() {
        XCTAssertNil(PhotoCodec.photo(from: Data(), side: 400))
        XCTAssertNil(PhotoCodec.photo(from: Data("not a picture".utf8), side: 400))
        XCTAssertNil(PhotoCodec.pair(from: Data([0xFF, 0xD8, 0xFF])))
        XCTAssertNil(PhotoCodec.photo(from: file(picture(width: 64, height: 64)), side: 0))
    }

    func testNoFileIsLargerThanTheStorageTakes() throws {
        // Nothing but noise is the hardest picture there is to press.
        let hard = file(picture(width: 1600, height: 1600, grain: 128), type: "public.png")
        for format in PhotoCodec.Format.allCases {
            let photo = try XCTUnwrap(PhotoCodec.photo(from: hard, side: PhotoCodec.fullSide, formats: [format]), "\(format)")
            XCTAssertLessThanOrEqual(photo.data.count, PhotoCodec.largestFile, "\(format)")
            XCTAssertGreaterThanOrEqual(photo.width, 400, "\(format)")
        }
    }

    func testAPictureThatWillNotFitComesOutSmallerRatherThanNotAtAll() throws {
        // As a JPEG, noise this large does not fit however hard it is pressed.
        let hard = file(picture(width: 1600, height: 1600, grain: 128), type: "public.png")
        let whole = try XCTUnwrap(PhotoCodec.shrunk(hard, side: PhotoCodec.fullSide))
        let hardest = try XCTUnwrap(PhotoCodec.written(whole, as: .jpeg, quality: PhotoCodec.Format.jpeg.qualities.last!))
        XCTAssertGreaterThan(hardest.count, PhotoCodec.largestFile, "The picture to try it on must be too large")

        let photo = try XCTUnwrap(PhotoCodec.photo(from: hard, side: PhotoCodec.fullSide, formats: [.jpeg]))
        XCTAssertLessThanOrEqual(photo.data.count, PhotoCodec.largestFile)
        XCTAssertLessThan(photo.width, PhotoCodec.fullSide)
        XCTAssertEqual(photo.width, photo.height)
    }

    // MARK: Names

    func testAPhotoIsNamedAfterWhatIsInIt() throws {
        let source = file(picture(width: 800, height: 600))
        let one = try XCTUnwrap(PhotoCodec.photo(from: source, side: 400))
        let again = try XCTUnwrap(PhotoCodec.photo(from: source, side: 400))
        let other = try XCTUnwrap(PhotoCodec.photo(from: file(picture(width: 800, height: 600, grain: 16)), side: 400))
        XCTAssertEqual(one.name, PhotoCodec.name(of: one.data, .heic))
        XCTAssertEqual(one.data == again.data, one.name == again.name)
        XCTAssertNotEqual(one.name, other.name)
        XCTAssertNotNil(one.name.range(of: "^[0-9a-f]{32}\\.heic$", options: .regularExpression))
    }

    func testTheNameIsTheBytesHash() {
        // SHA-256 of "abc" begins ba7816bf 8f01cfea 414140de 5dae2223.
        XCTAssertEqual(PhotoCodec.name(of: Data("abc".utf8), .heic), "ba7816bf8f01cfea414140de5dae2223.heic")
        XCTAssertEqual(PhotoCodec.name(of: Data("abc".utf8), .jpeg), "ba7816bf8f01cfea414140de5dae2223.jpg")
    }

    func testAFileIsHeldAgainstItsName() {
        let bytes = Data("abc".utf8)
        XCTAssertTrue(PhotoCodec.matches(bytes, name: "ba7816bf8f01cfea414140de5dae2223.heic"))
        XCTAssertFalse(PhotoCodec.matches(Data("abd".utf8), name: "ba7816bf8f01cfea414140de5dae2223.heic"))
        XCTAssertFalse(PhotoCodec.matches(bytes, name: "ba7816bf8f01cfea414140de5dae2223.png"))
        XCTAssertFalse(PhotoCodec.matches(bytes, name: "ba7816bf8f01cfea414140de5dae2223"))
    }

    func testAFormatIsKnownByAFilesEnding() {
        XCTAssertEqual(PhotoCodec.Format(fileName: "3f2a9c.heic"), .heic)
        XCTAssertEqual(PhotoCodec.Format(fileName: "3F2A9C.JPG"), .jpeg)
        XCTAssertNil(PhotoCodec.Format(fileName: "3f2a9c.png"))
        XCTAssertNil(PhotoCodec.Format(fileName: "heic"))
        XCTAssertEqual(PhotoCodec.Format.heic.contentType, "image/heic")
        XCTAssertEqual(PhotoCodec.Format.jpeg.contentType, "image/jpeg")
    }
}
#endif
