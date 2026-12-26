//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import SwiftUI

/// Draws the soft placeholder a poster has until its picture arrives. The package the other apps use for it,
/// BlurHashKit, does not build for this kind of Mac app. The format is described at blurha.sh.
extension Image {

    init?(blurHash: String, size: CGSize) {
        guard let image = GratisMacBlurHash.image(blurHash, width: Int(size.width), height: Int(size.height)) else { return nil }

        self.init(uiImage: image)
    }
}

private enum GratisMacBlurHash {

    private static let digits: [Character: Int] = Dictionary(
        uniqueKeysWithValues: "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~"
            .enumerated()
            .map { ($1, $0) }
    )

    private static func number(_ text: ArraySlice<Character>) -> Int? {
        var value = 0

        for character in text {
            guard let digit = digits[character] else { return nil }

            value = value * 83 + digit
        }

        return value
    }

    private static func linear(_ value: Int) -> Float {
        let part = Float(value) / 255
        return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
    }

    private static func encoded(_ value: Float) -> UInt8 {
        let part = min(max(value, 0), 1)
        return UInt8((part <= 0.0031308 ? part * 12.92 : 1.055 * pow(part, 1 / 2.4) - 0.055) * 255 + 0.5)
    }

    private static func colors(_ text: [Character], across: Int, down: Int) -> [SIMD3<Float>]? {
        guard let brightest = number(text[1 ..< 2]), let average = number(text[2 ..< 6]) else { return nil }

        var colors = [SIMD3(linear(average >> 16 & 255), linear(average >> 8 & 255), linear(average & 255))]
        let largest = Float(brightest + 1) / 166

        for index in 1 ..< across * down {
            guard let value = number(text[4 + index * 2 ..< 6 + index * 2]) else { return nil }

            let parts = SIMD3(Float(value / 361), Float(value / 19 % 19), Float(value % 19))
            let signed = (parts - 9) / 9

            colors.append(SIMD3(
                signed.x * abs(signed.x) * largest,
                signed.y * abs(signed.y) * largest,
                signed.z * abs(signed.z) * largest
            ))
        }

        return colors
    }

    static func image(_ hash: String, width: Int, height: Int) -> UIImage? {
        let text = Array(hash)

        guard width > 0, height > 0, text.count >= 6, let size = number(text[0 ..< 1]) else { return nil }

        let across = size % 9 + 1
        let down = size / 9 + 1

        guard text.count == 4 + 2 * across * down, let colors = colors(text, across: across, down: down) else { return nil }

        var pixels: [UInt8] = []
        pixels.reserveCapacity(width * height * 4)

        for y in 0 ..< height {
            for x in 0 ..< width {
                var color = SIMD3<Float>.zero

                for j in 0 ..< down {
                    for i in 0 ..< across {
                        let wave = cos(.pi * Float(x * i) / Float(width)) * cos(.pi * Float(y * j) / Float(height))
                        color += colors[j * across + i] * wave
                    }
                }

                pixels += [encoded(color.x), encoded(color.y), encoded(color.z), 255]
            }
        }

        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              )
        else { return nil }

        return UIImage(cgImage: image)
    }
}
#endif
