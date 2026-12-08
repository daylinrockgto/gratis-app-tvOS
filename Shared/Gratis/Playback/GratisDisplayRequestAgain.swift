//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

#if os(tvOS)
import AVKit
import CoreMedia
import UIKit
#endif

/// Gets tvOS to act on the player's display request when it was drowned by requests for
/// rates no display mode has.
///
/// Measured on the Apple TV on 2026-12-08 with one 2160p SDR film at 23.976 frames a second.
/// The MPV player builds its display request from the frame rate it is measuring, and makes a
/// new request each time that number changes. This film's first frames are uneven, so the
/// number crept from 18.9 to 23.976 over four and a half seconds and the player made about 45
/// requests, one every tenth of a second, each for a rate no display mode has. tvOS acted on
/// none of them, and it did not act on the last and correct one either. The film played at
/// 60 Hz. A title whose number is right from its first frame makes one request and tvOS
/// switches at once.
///
/// What makes tvOS look again is a request that differs. A request for a rate no mode has,
/// followed at once by the request that was there, moved the screen from 60 to 24 with one
/// mode switch of three seconds. Clearing the request and making it again works too, but the
/// clear is a mode switch of its own, and the picture holds for both.
///
/// So this reads the player's frame rate four times a second for the first minute of a title.
/// Only when it has seen a rate no mode has, and the number has then held on a real one for a
/// second and a half, does it look at the screen. If a request is in place, tvOS is not
/// changing mode, and the screen's rate does not fit the title's, it makes that pair of
/// requests once. A title that makes one clean request is never touched, because the same
/// pair on a screen that already fits holds the picture for a needless two and a half seconds.
///
/// The film still plays its first six seconds at 60 Hz and then holds for the switch. The
/// player library would have to ask once, with the file's own rate, for that to go away.
@MainActor
enum GratisDisplayRequestAgain {

    /// How long the frame rate has to hold on a real rate before the screen is looked at.
    /// tvOS starts a switch it means to make within a tenth of a second.
    private static let settle: Duration = .milliseconds(1500)

    /// How often the player's frame rate is read, and for how long after a title loads.
    /// The player does not tell the app when the number changes.
    private static let look: Duration = .milliseconds(250)
    private static let longestWatch: Duration = .seconds(60)

    /// A rate no display mode has. The player's own request for 21.117 did nothing, and neither did this.
    private static let noModeRate: Float = 21

    private static var title: ObjectIdentifier?
    private static var task: Task<Void, Never>?

    #if DEBUG
    /// What this did for the title in the player, with the clock time of each step, for the debug report.
    private(set) static var notes: [String] = []
    #endif

    private static func note(_ text: @autoclosure () -> String) {
        #if DEBUG
        notes.append(String(format: "%.2f ", Date().timeIntervalSince1970) + text())
        #endif
    }

    /// Call when the player has a title's media information. Only the first call for a
    /// title does anything.
    ///
    /// - Parameters:
    ///   - title: The loaded title. Only its identity is kept.
    ///   - frameRate: The frames a second the player reads at the moment of the call. Its
    ///     display request is built from this number.
    ///   - isStillLoaded: Whether that title is still the one in the player.
    static func watch(
        title: AnyObject,
        frameRate: @escaping @MainActor () -> Double?,
        isStillLoaded: @escaping @MainActor () -> Bool
    ) {
        #if os(tvOS)
        let id = ObjectIdentifier(title)

        guard self.title != id else { return }

        self.title = id

        #if DEBUG
        notes = []
        // A debug build launched with -GratisDebugNoRequestAgain YES does nothing, to show what happens without this.
        guard !UserDefaults.standard.bool(forKey: "GratisDebugNoRequestAgain") else {
            note("switched off by the launch argument")
            return
        }

        #endif

        task?.cancel()
        task = Task { @MainActor in
            var sawNoModeRate = false
            var held: Duration = .zero
            var watched: Duration = .zero

            while watched < longestWatch {
                try? await Task.sleep(for: look)
                watched += look

                guard !Task.isCancelled, isStillLoaded() else { return }
                guard let rate = frameRate(), rate > 1 else { continue }
                guard isModeRate(rate) else {
                    if !sawNoModeRate {
                        note("the player reads \(rate) frames a second, a rate no mode has")
                    }

                    sawNoModeRate = true
                    held = .zero
                    continue
                }
                guard sawNoModeRate else { continue }

                if held == .zero {
                    note("the player reads \(rate), screen \(UIScreen.main.maximumFramesPerSecond)")
                }

                held += look

                guard held >= settle, let manager = manager(), !manager.isDisplayModeSwitchInProgress else { continue }
                guard manager.isDisplayCriteriaMatchingEnabled,
                      let request = manager.preferredDisplayCriteria,
                      !fits(screen: UIScreen.main.maximumFramesPerSecond, frameRate: rate),
                      let other = noModeRequest()
                else {
                    note("left alone, screen \(UIScreen.main.maximumFramesPerSecond)")
                    return
                }

                manager.preferredDisplayCriteria = other
                manager.preferredDisplayCriteria = request
                note("asked again, screen \(UIScreen.main.maximumFramesPerSecond)")
                return
            }
        }
        #endif
    }

    /// Call when the player lets go of its title.
    static func stopped() {
        task?.cancel()
        task = nil
        title = nil
    }

    /// Whether the player turns this number into one of the rates displays have. The same
    /// list and the same closeness as the player uses for its request.
    static func isModeRate(_ frameRate: Double) -> Bool {
        let rates = [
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

        return rates.contains { abs($0 - frameRate) < 0.001 }
    }

    /// Whether a screen at `screen` frames a second shows every frame of the title for the
    /// same length of time. 24 fits 23.976 and 24. 60 fits 29.97, 30, 59.94 and 60, and
    /// does not fit 23.976 or 25.
    static func fits(screen: Int, frameRate: Double) -> Bool {
        let rate = Int(frameRate.rounded())

        guard rate > 0, screen > 0 else { return true }

        return screen % rate == 0
    }

    #if os(tvOS)
    private static func manager() -> AVDisplayManager? {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.avDisplayManager
    }

    /// The request that was tried on the Apple TV: an SDR picture at a rate no mode has.
    /// It is replaced before tvOS can act on it.
    private static func noModeRequest() -> AVDisplayCriteria? {
        let extensions: [String: Any] = [
            kCMFormatDescriptionExtension_ColorPrimaries as String: kCMFormatDescriptionColorPrimaries_ITU_R_709_2,
            kCMFormatDescriptionExtension_TransferFunction as String: kCMFormatDescriptionTransferFunction_ITU_R_709_2,
            kCMFormatDescriptionExtension_YCbCrMatrix as String: kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2,
            kCMFormatDescriptionExtension_FullRangeVideo as String: false,
            kCMFormatDescriptionExtension_BitsPerComponent as String: 10,
        ]

        var description: CMVideoFormatDescription?

        let status = CMVideoFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            codecType: kCMVideoCodecType_HEVC,
            width: 3840,
            height: 2160,
            extensions: extensions as CFDictionary,
            formatDescriptionOut: &description
        )

        guard status == noErr, let description else { return nil }

        return AVDisplayCriteria(refreshRate: noModeRate, formatDescription: description)
    }
    #endif
}
