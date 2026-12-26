//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

// Generates the Gratis tvOS app icon layers, Top Shelf images, the iPhone and
// iPad app icon and the in-app logo images from the source artwork. The source
// files are scaled and placed on ink. Nothing is redrawn.
//
// Run from the repo root:
//   xcrun --sdk macosx swift Tools/Gratis/GenerateArtwork.swift <path to the Logo folder>

import AppKit
import CoreGraphics
import Foundation

let arguments = CommandLine.arguments

guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("Usage: GenerateArtwork.swift <path to the Logo folder>\n".utf8))
    exit(1)
}

let source = URL(fileURLWithPath: arguments[1], isDirectory: true)
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)

let ink = CGColor(srgbRed: 8 / 255, green: 10 / 255, blue: 8 / 255, alpha: 1)

func load(_ name: String) -> CGImage {
    let url = source.appendingPathComponent(name)

    guard let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        FileHandle.standardError.write(Data("Cannot read \(url.path)\n".utf8))
        exit(1)
    }

    return image
}

/// Draws `image` centered on a canvas, scaled so its height is `fraction` of the canvas height.
func render(
    _ image: CGImage?,
    width: Int,
    height: Int,
    fraction: CGFloat,
    background: CGColor?,
    to path: String
) {
    let alpha: CGImageAlphaInfo = background == nil ? .premultipliedLast : .noneSkipLast

    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: alpha.rawValue
    ) else {
        exit(1)
    }

    context.interpolationQuality = .high

    if let background {
        context.setFillColor(background)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }

    if let image {
        let side = CGFloat(height) * fraction
        let scaledWidth = side * CGFloat(image.width) / CGFloat(image.height)

        context.draw(
            image,
            in: CGRect(
                x: (CGFloat(width) - scaledWidth) / 2,
                y: (CGFloat(height) - side) / 2,
                width: scaledWidth,
                height: side
            )
        )
    }

    let url = root.appendingPathComponent(path)

    guard let output = context.makeImage(),
          let data = NSBitmapImageRep(cgImage: output).representation(using: .png, properties: [:])
    else {
        exit(1)
    }

    do {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        print("Wrote \(path)")
    } catch {
        FileHandle.standardError.write(Data("Cannot write \(path): \(error)\n".utf8))
        exit(1)
    }
}

/// Draws the mark's tile over the whole iPhone and iPad icon. iOS rounds the corners itself, so the tile's own rounded
/// corners are filled with the colour at the nearest edge of the tile, towards its center.
func renderPhoneIcon(_ image: CGImage, to path: String) {
    let side = 2000
    // The tile is 1956 by 1910 in the 2000 by 2000 source. This square lies inside its straight edges.
    let crop = 1880
    let origin = (x: 61, y: 60)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!

    guard let input = CGContext(
        data: nil,
        width: side,
        height: side,
        bitsPerComponent: 8,
        bytesPerRow: side * 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ), let filled = CGContext(
        data: nil,
        width: crop,
        height: crop,
        bitsPerComponent: 8,
        bytesPerRow: crop * 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        exit(1)
    }

    input.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

    let from = input.data!.bindMemory(to: UInt8.self, capacity: side * side * 4)
    let to = filled.data!.bindMemory(to: UInt8.self, capacity: crop * crop * 4)
    let center = Double(side) / 2

    func isInside(_ x: Double, _ y: Double) -> Bool {
        from[(Int(y) * side + Int(x)) * 4 + 3] == 255
    }

    for row in 0 ..< crop {
        for column in 0 ..< crop {
            var x = Double(column + origin.x)
            var y = Double(row + origin.y)

            if !isInside(x, y) {
                let length = ((center - x) * (center - x) + (center - y) * (center - y)).squareRoot()
                let step = (x: (center - x) / length, y: (center - y) / length)

                while !isInside(x, y) {
                    x += step.x
                    y += step.y
                }

                // Past the soft edge of the tile.
                x += step.x * 6
                y += step.y * 6
            }

            let source = (Int(y) * side + Int(x)) * 4
            let target = (row * crop + column) * 4

            for channel in 0 ..< 3 {
                to[target + channel] = from[source + channel]
            }
        }
    }

    render(filled.makeImage(), width: 1024, height: 1024, fraction: 1, background: ink, to: path)
}

let mark = load("Gratis logo favicon.png")
let lockup = load("Gratis logo white transparent.png")

let brand = "Swiftfin tvOS/Resources/Assets.xcassets/App Icon & Top Shelf Image.brandassets"
let shared = "Shared/Resources/Assets.xcassets"

// App icon. The back layer is ink and the front layer is the mark.

for (stack, name, width, height) in [
    ("App Icon.imagestack", "", 400, 240),
    ("App Icon.imagestack", "@2x", 800, 480),
    ("App Icon - App Store.imagestack", "", 1280, 768),
] {
    render(
        nil,
        width: width,
        height: height,
        fraction: 0,
        background: ink,
        to: "\(brand)/\(stack)/Back.imagestacklayer/Content.imageset/back\(name).png"
    )
    render(
        mark,
        width: width,
        height: height,
        fraction: 0.72,
        background: nil,
        to: "\(brand)/\(stack)/Front.imagestacklayer/Content.imageset/front\(name).png"
    )
}

// Top Shelf. The lockup for dark backgrounds on ink.

for (set, width) in [("Top Shelf Image.imageset", 1920), ("Top Shelf Image Wide.imageset", 2320)] {
    for scale in [1, 2] {
        render(
            lockup,
            width: width * scale,
            height: 720 * scale,
            fraction: 0.82,
            background: ink,
            to: "\(brand)/\(set)/top-shelf\(scale == 1 ? "" : "@2x").png"
        )
    }
}

// In-app logo images.

for scale in [1, 2, 3] {
    let suffix = scale == 1 ? "" : "@\(scale)x"

    render(
        lockup,
        width: 400 * scale,
        height: 400 * scale,
        fraction: 1,
        background: nil,
        to: "\(shared)/gratis-lockup.imageset/gratis-lockup\(suffix).png"
    )
    render(
        mark,
        width: 100 * scale,
        height: 100 * scale,
        fraction: 1,
        background: nil,
        to: "\(shared)/gratis-mark.imageset/gratis-mark\(suffix).png"
    )
}

// iPhone and iPad. The app icon is the mark's own tile over the whole square, with no transparency.
// The lockup for light backgrounds is shown when the viewer picks the light appearance.

let phone = "Swiftfin/Resources/Assets.xcassets"
let lightLockup = load("Gratis logo black transparent.png")

renderPhoneIcon(mark, to: "\(phone)/AppIcon.appiconset/AppIcon.png")

for scale in [1, 2, 3] {
    render(
        lightLockup,
        width: 400 * scale,
        height: 400 * scale,
        fraction: 1,
        background: nil,
        to: "\(phone)/gratis-lockup-light.imageset/gratis-lockup-light\(scale == 1 ? "" : "@\(scale)x").png"
    )
}
