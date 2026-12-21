// Cuts the object out of a resource card and saves it as a square icon with a clear
// background. The port markers on the board use these icons (see Pieces/README.md).
//
//   swiftc -O Tools/resource_icons.swift -o /tmp/resource_icons
//   /tmp/resource_icons <card image> <icon.png> <x> <y> <width> <height> [side]
//
// x, y, width and height say where on the card to look, as fractions of the picture from
// its top left: a box around the object keeps other things on the card out of the icon.
// The object is found with the system's subject lifting (macOS 14 or later).

import AppKit
import CoreImage
import Foundation
import Vision

let arguments = CommandLine.arguments
guard arguments.count >= 7,
      let picture = NSImage(contentsOfFile: arguments[1]),
      let card = picture.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("usage: resource_icons <card image> <icon.png> <x> <y> <width> <height> [side]")
    exit(1)
}
let box = arguments[3...6].map { CGFloat(Double($0) ?? 0) }
let side = arguments.count > 7 ? Int(arguments[7]) ?? 320 : 320
let width = CGFloat(card.width), height = CGFloat(card.height)
guard let region = card.cropping(to: CGRect(x: box[0] * width, y: box[1] * height, width: box[2] * width, height: box[3] * height)) else {
    print("the box lies outside the picture")
    exit(1)
}

let handler = VNImageRequestHandler(cgImage: region)
let request = VNGenerateForegroundInstanceMaskRequest()
try handler.perform([request])
guard let found = request.results?.first else {
    print("no object found in the box")
    exit(1)
}
let lifted = try found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true)
let object = CIImage(cvPixelBuffer: lifted)
guard let cut = CIContext().createCGImage(object, from: object.extent) else { exit(1) }

// Centred in a square, with a little air around it.
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
canvas.interpolationQuality = .high
let room = CGFloat(side) * 0.94
let scale = min(room / CGFloat(cut.width), room / CGFloat(cut.height))
let size = CGSize(width: CGFloat(cut.width) * scale, height: CGFloat(cut.height) * scale)
canvas.draw(cut, in: CGRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2, width: size.width, height: size.height))
let icon = NSBitmapImageRep(cgImage: canvas.makeImage()!)
try icon.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arguments[2]))
print("saved \(arguments[2]): \(side) × \(side)")
