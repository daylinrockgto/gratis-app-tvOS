//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI

#if os(tvOS)
import AVKit
import CoreMedia
import UIKit
#endif

/// Asks tvOS for the title's display mode from what the server knows about the file, before
/// the player opens it.
///
/// The MPV player library builds its own request from the frame rate it measures over the
/// frames it has decoded. On most titles that number is right from the first frame and the
/// screen switches before the picture moves. On one 2160p SDR film at 23.976 frames a second
/// the number crept from 18.9 to 23.976 over four and a half seconds, tvOS acted on none of
/// the player's requests, and the film's first six seconds were shown at 60 Hz before
/// `GratisDisplayRequestAgain` made tvOS look again.
///
/// The server reads each video stream's rate when it scans the file (`RealFrameRate` and
/// `AverageFrameRate`). This makes the request from that rate, with the dynamic range the
/// player library will ask for, as soon as the player is handed the title. tvOS starts the
/// switch before the first frame, and the player waits for it, as it already does for a
/// switch it asked for itself. When the player's own request comes it asks for the same
/// mode, so tvOS does not switch again.
///
/// When the server has no rate, or one that no display mode has, or the title is
/// transcoded from HDR, nothing is asked here and the player and `GratisDisplayRequestAgain`
/// work as before.
@MainActor
enum GratisDisplayRequestFirst {

    /// The rates display modes have, in the order the player library lists them.
    static let modeRates: [Double] = [
        24000.0 / 1001,
        24,
        25,
        30000.0 / 1001,
        30,
        48000.0 / 1001,
        48,
        50,
        60000.0 / 1001,
        60,
        100,
        120_000.0 / 1001,
        120,
    ]

    #if os(tvOS)
    /// The request made here, so that it can be taken back if the player never takes over.
    private static var made: AVDisplayCriteria?
    #endif

    #if DEBUG
    /// What this did for the title in the player, with the clock time of each step, for the debug report.
    private(set) static var notes: [String] = []
    #endif

    private static func note(_ text: @autoclosure () -> String) {
        #if DEBUG
        notes.append(String(format: "%.2f ", Date().timeIntervalSince1970) + text())
        #endif
    }

    /// The display mode rate for a rate the server reports, or nil when no mode has it.
    /// 23.976025 is 24000 / 1001. A rate is never rounded to the next whole number.
    static func modeRate(_ value: Float?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }

        return modeRates.first { abs($0 - Double(value)) < 0.01 }
    }

    /// Call when the player is handed a title, before it opens the file.
    ///
    /// - Parameters:
    ///   - item: The title, with the server's description of its media source.
    ///   - outputUsesHDR: Whether the player shows HDR as HDR. The player library asks for an
    ///     SDR mode for an HDR title when it does not.
    ///   - showsDolbyVision: Whether the player can show Dolby Vision as Dolby Vision.
    static func request(for item: MediaPlayerItem, outputUsesHDR: Bool, showsDolbyVision: Bool) {
        #if os(tvOS)
        #if DEBUG
        notes = []
        // A debug build launched with -GratisDebugNoRequestFirst YES does nothing, to show what happens without this.
        guard !UserDefaults.standard.bool(forKey: "GratisDebugNoRequestFirst") else {
            note("switched off by the launch argument")
            return
        }

        #endif

        guard let stream = item.videoStreams.first else {
            note("no video stream from the server, left to the player")
            return
        }

        note(
            "the server reports \(stream.realFrameRate.map { "\($0)" } ?? "no") real and \(stream.averageFrameRate.map { "\($0)" } ?? "no") average frames a second, \(stream.videoRangeType?.rawValue ?? "no range")"
        )

        guard stream.isInterlaced != true else {
            note("interlaced, left to the player")
            return
        }
        guard let rate = modeRate(stream.realFrameRate) ?? modeRate(stream.averageFrameRate) else {
            note("no rate a display mode has, left to the player")
            return
        }

        let isTranscoding = item.mediaSource.transcodingURL != nil
        let range = DynamicRange(stream: stream, outputUsesHDR: outputUsesHDR, showsDolbyVision: showsDolbyVision)

        // A transcode can change the picture's range. Only SDR stays what the file says.
        guard !isTranscoding || range == .sdr else {
            note("transcoded from \(range), left to the player")
            return
        }
        guard let window = window(), window.avDisplayManager.isDisplayCriteriaMatchingEnabled else {
            note("tvOS display matching is off")
            return
        }
        guard let criteria = criteria(stream: stream, rate: rate, range: range) else {
            note("no request could be made for \(stream.codec ?? "no codec")")
            return
        }

        window.avDisplayManager.preferredDisplayCriteria = criteria
        made = criteria
        note("asked for \(rate) Hz \(range), screen \(window.screen.maximumFramesPerSecond)")
        #endif
    }

    /// Call when the player stops for good. Takes the request back only if it is still the one
    /// made here. Once the player has made its own, the player takes it back itself.
    static func stopped() {
        #if os(tvOS)
        defer { made = nil }

        guard let made,
              let manager = window()?.avDisplayManager,
              let current = manager.preferredDisplayCriteria,
              current === made || current.isEqual(made) else { return }

        manager.preferredDisplayCriteria = nil
        note("taken back, the player never made its own")
        #endif
    }

    #if os(tvOS)

    /// The dynamic range the player library asks for, from what the server says about the stream.
    enum DynamicRange: String, CustomStringConvertible {

        case sdr
        case hdr10
        case hlg
        case dolbyVision

        var description: String {
            rawValue
        }

        init(stream: MediaStream, outputUsesHDR: Bool, showsDolbyVision: Bool) {
            let type = stream.videoRangeType ?? .sdr

            let isHDR: Bool = switch type {
            case .sdr, .unknown, .doviWithSDR, .doviInvalid: false
            default: true
            }

            // The player shows HDR as SDR when its output does not use HDR, and asks for SDR.
            guard isHDR, outputUsesHDR else {
                self = .sdr
                return
            }

            // The player library asks for Dolby Vision only for single layer profile 5, and
            // profile 8 with an HDR10 or HLG base. Profile 7 is asked for as its HDR10 base.
            let profile = stream.dvProfile ?? 0
            let compatibility = stream.dvBlSignalCompatibilityID ?? -1
            let isSingleLayer = (profile == 5 && compatibility == 0) || (profile == 8 && [1, 4].contains(compatibility))

            if showsDolbyVision, isSingleLayer, UIDevice.PlaybackCapabilities.supportsDolbyVision {
                self = .dolbyVision
                return
            }

            switch type {
            case .hlg, .doviWithHLG:
                self = .hlg
            default:
                self = .hdr10
            }
        }
    }

    /// The app's key window. Its display manager is the one the player library asks.
    private static func window() -> UIWindow? {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    /// A display request in the same terms the player library uses, so tvOS picks the same mode
    /// from both and the player's own request is not a second switch.
    private static func criteria(stream: MediaStream, rate: Double, range: DynamicRange) -> AVDisplayCriteria? {
        var codec: CMVideoCodecType

        switch stream.codec?.lowercased() {
        case "h264", "avc1": codec = kCMVideoCodecType_H264
        case "hevc", "h265", "hev1", "hvc1", "dvh1", "dvhe": codec = kCMVideoCodecType_HEVC
        case "av1", "av01": codec = kCMVideoCodecType_AV1
        case "vp9", "vp09": codec = kCMVideoCodecType_VP9
        case "mpeg4": codec = kCMVideoCodecType_MPEG4Video
        case "mpeg2video": codec = kCMVideoCodecType_MPEG2Video
        default: return nil
        }

        var extensions: [String: Any] = [:]

        switch range {
        case .sdr:
            extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] = kCMFormatDescriptionColorPrimaries_ITU_R_709_2
            extensions[kCMFormatDescriptionExtension_TransferFunction as String] = kCMFormatDescriptionTransferFunction_ITU_R_709_2
            extensions[kCMFormatDescriptionExtension_YCbCrMatrix as String] = kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2

        case .hdr10, .dolbyVision:
            extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] = kCMFormatDescriptionColorPrimaries_ITU_R_2020
            extensions[kCMFormatDescriptionExtension_TransferFunction as String] = kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ
            extensions[kCMFormatDescriptionExtension_YCbCrMatrix as String] = kCMFormatDescriptionYCbCrMatrix_ITU_R_2020

        case .hlg:
            extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] = kCMFormatDescriptionColorPrimaries_ITU_R_2020
            extensions[kCMFormatDescriptionExtension_TransferFunction as String] = kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG
            extensions[kCMFormatDescriptionExtension_YCbCrMatrix as String] = kCMFormatDescriptionYCbCrMatrix_ITU_R_2020
        }

        if let depth = stream.bitDepth, depth > 0 {
            extensions[kCMFormatDescriptionExtension_BitsPerComponent as String] = depth
        }

        if range == .dolbyVision {
            // The player library's Dolby Vision configuration record: version 1.0, an RPU and a
            // base layer, no enhancement layer.
            let profile = stream.dvProfile ?? 8
            let level = min(max(stream.dvLevel ?? 6, 1), 15)
            let compatibility = stream.dvBlSignalCompatibilityID ?? 1
            let flags = UInt16(profile << 9 | level << 3 | 0b101)
            let record = Data([1, 0, UInt8(flags >> 8), UInt8(flags & 0xFF), UInt8(compatibility << 4)] + Array(
                repeating: UInt8(0),
                count: 19
            ))

            extensions[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] = [
                profile > 7 ? "dvvC" : "dvcC": record,
            ]
            codec = kCMVideoCodecType_DolbyVisionHEVC
        }

        var description: CMVideoFormatDescription?

        let status = CMVideoFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            codecType: codec,
            width: Int32(stream.width ?? 1920),
            height: Int32(stream.height ?? 1080),
            extensions: extensions as CFDictionary,
            formatDescriptionOut: &description
        )

        guard status == noErr, let description else { return nil }

        return AVDisplayCriteria(refreshRate: Float(rate), formatDescription: description)
    }
    #endif
}
