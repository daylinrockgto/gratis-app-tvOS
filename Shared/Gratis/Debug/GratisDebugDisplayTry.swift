//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import AVKit
import CoreMedia
import UIKit

/// Asks tvOS for a display mode by hand while something plays, to find what it takes to
/// make tvOS change the screen's frame rate.
///
/// One 2160p SDR film at 23.976 frames a second stayed at 60 Hz on the Apple TV while every
/// other 23.976 title went to 24. The player's own request is built inside the MPVUI package
/// from the file's size, codec and colour. Each command here replaces that request with one
/// that differs in a single way. The debug `status` then shows whether tvOS flagged a switch
/// and what frame rate the screen ended on. The player can put its own request back at any
/// time, and the status shows that too.
///
/// - `gratis.debug.displayTry0` to `displayTry7` ask for the variants below, in order.
/// - `gratis.debug.displayTryAgain` clears the request that is there and makes it again two
///   seconds later, to tell a request tvOS will not act on from one made too early.
/// - `gratis.debug.displayTryClear` clears the request.
/// - `gratis.debug.displayTryNudge` asks for a rate no display mode has and puts the request that was
///   there straight back, with no clear between. `displayTryNudgeSlow` waits half a second between the two.
@MainActor
enum GratisDebugDisplayTry {

    private struct Variant {

        let name: String
        let codec: CMVideoCodecType
        let width: Int32
        let height: Int32
        let rate: Float
        /// Bits for each colour, or nil for a request with no colour description at all.
        let depth: Int?
    }

    private static let film = Float(24000.0 / 1001)

    private static let variants: [Variant] = [
        .init(name: "hevc 2160p 10 bit BT.709 23.976", codec: kCMVideoCodecType_HEVC, width: 3840, height: 2160, rate: film, depth: 10),
        .init(name: "hevc 2160p 8 bit BT.709 23.976", codec: kCMVideoCodecType_HEVC, width: 3840, height: 2160, rate: film, depth: 8),
        .init(name: "hevc 2160p no colour 23.976", codec: kCMVideoCodecType_HEVC, width: 3840, height: 2160, rate: film, depth: nil),
        .init(name: "hevc 1080p 10 bit BT.709 23.976", codec: kCMVideoCodecType_HEVC, width: 1920, height: 1080, rate: film, depth: 10),
        .init(name: "hevc 1080p no colour 23.976", codec: kCMVideoCodecType_HEVC, width: 1920, height: 1080, rate: film, depth: nil),
        .init(name: "h264 1080p 8 bit BT.709 23.976", codec: kCMVideoCodecType_H264, width: 1920, height: 1080, rate: film, depth: 8),
        .init(name: "hevc 2160p 10 bit BT.709 24", codec: kCMVideoCodecType_HEVC, width: 3840, height: 2160, rate: 24, depth: 10),
        .init(name: "hevc 2160p 10 bit BT.709 60", codec: kCMVideoCodecType_HEVC, width: 3840, height: 2160, rate: 60, depth: 10),
    ]

    static let commands = variants.indices.map { "displayTry\($0)" }
        + ["displayTryAgain", "displayTryClear", "displayTryNudge", "displayTryNudgeSlow"]

    private static var last: [String: Any] = [:]

    /// What was last asked for by hand, for the debug status.
    static func describe() -> [String: Any] {
        last
    }

    static func handle(_ command: String) {
        guard let manager = manager() else { return }

        switch command {
        case "displayTryClear":
            manager.preferredDisplayCriteria = nil
            note("cleared")

        case "displayTryAgain":
            guard let criteria = manager.preferredDisplayCriteria else {
                note("again: there was no request to make again")
                return
            }

            manager.preferredDisplayCriteria = nil
            note("again: cleared")

            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                manager.preferredDisplayCriteria = criteria
                note("again: asked again")
            }

        case "displayTryNudge", "displayTryNudgeSlow":
            // A request for a rate no display mode has, then the request that was there. With no clear between.
            guard let criteria = manager.preferredDisplayCriteria, let format = format(for: variants[0]) else {
                note("nudge: there was no request to make again")
                return
            }

            manager.preferredDisplayCriteria = AVDisplayCriteria(refreshRate: 21, formatDescription: format)

            if command == "displayTryNudge" {
                manager.preferredDisplayCriteria = criteria
                note("nudge: another rate and back at once")
            } else {
                note("nudge: another rate")

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    manager.preferredDisplayCriteria = criteria
                    note("nudge: back after half a second")
                }
            }

        default:
            guard let index = Int(command.dropFirst("displayTry".count)),
                  variants.indices.contains(index)
            else { return }

            let variant = variants[index]

            guard let format = format(for: variant) else {
                note("\(variant.name): no format description could be made")
                return
            }

            manager.preferredDisplayCriteria = AVDisplayCriteria(refreshRate: variant.rate, formatDescription: format)
            note(variant.name)
        }
    }

    private static func note(_ name: String) {
        last = ["name": name, "time": Date().timeIntervalSince1970]
    }

    private static func manager() -> AVDisplayManager? {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.avDisplayManager
    }

    private static func format(for variant: Variant) -> CMVideoFormatDescription? {
        var extensions: [String: Any] = [:]

        if let depth = variant.depth {
            extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] = kCMFormatDescriptionColorPrimaries_ITU_R_709_2
            extensions[kCMFormatDescriptionExtension_TransferFunction as String] = kCMFormatDescriptionTransferFunction_ITU_R_709_2
            extensions[kCMFormatDescriptionExtension_YCbCrMatrix as String] = kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2
            extensions[kCMFormatDescriptionExtension_FullRangeVideo as String] = false
            extensions[kCMFormatDescriptionExtension_BitsPerComponent as String] = depth
        }

        var description: CMVideoFormatDescription?

        let status = CMVideoFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            codecType: variant.codec,
            width: variant.width,
            height: variant.height,
            extensions: extensions.isEmpty ? nil : extensions as CFDictionary,
            formatDescriptionOut: &description
        )

        return status == noErr ? description : nil
    }
}
#endif
