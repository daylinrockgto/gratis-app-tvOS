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
import UIKit
#endif

/// Makes the player's display request a second time when tvOS did not act on the first.
///
/// Measured on the Apple TV on 2026-12-07 with one 2160p SDR film at 23.976 frames a second.
/// The MPV player's request for 23.976 Hz was in place and tvOS left the screen at 60 Hz.
/// The same request, cleared and made again two seconds later, moved the screen to 24. So
/// the request was good and was made too early for tvOS to act on it.
///
/// Once for each title, a little after its picture starts to move, this looks at the
/// screen. If a request is in place, tvOS is not changing mode, and the screen's rate does
/// not fit the title's, the request is cleared and put back two seconds later. A title
/// whose screen already fits is left alone, so a start that works today does not change.
///
/// The two waits are the ones that worked by hand. Shorter ones have not been tried.
@MainActor
enum GratisDisplayRequestAgain {

    /// How long after the picture starts to move before the screen is looked at.
    private static let settle: Duration = .seconds(2)

    /// How long the request stays cleared before it is put back.
    private static let gap: Duration = .seconds(2)

    private static var checked: ObjectIdentifier?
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

    /// Call when a title is playing and its picture moves. Only the first call for a
    /// title does anything.
    ///
    /// - Parameters:
    ///   - title: The loaded title. Only its identity is kept.
    ///   - frameRate: The title's frames a second as the player reads them from the file. The player's own
    ///     request is built from the same number. The server's number can differ.
    ///   - isStillLoaded: Whether that title is still the one in the player.
    static func pictureMoves(
        title: AnyObject,
        frameRate: Float,
        isStillLoaded: @escaping @MainActor () -> Bool
    ) {
        #if os(tvOS)
        let id = ObjectIdentifier(title)

        guard checked != id else { return }

        checked = id

        #if DEBUG
        notes = []
        #endif
        note("playing at \(frameRate) frames a second, screen \(UIScreen.main.maximumFramesPerSecond)")

        guard frameRate > 1 else { return }

        task?.cancel()
        task = Task { @MainActor in
            try? await Task.sleep(for: settle)

            guard !Task.isCancelled,
                  isStillLoaded(),
                  let manager = manager(),
                  manager.isDisplayCriteriaMatchingEnabled,
                  !manager.isDisplayModeSwitchInProgress,
                  let request = manager.preferredDisplayCriteria,
                  !fits(screen: UIScreen.main.maximumFramesPerSecond, frameRate: frameRate)
            else {
                note("left alone, screen \(UIScreen.main.maximumFramesPerSecond)")
                return
            }

            manager.preferredDisplayCriteria = nil
            note("cleared, screen \(UIScreen.main.maximumFramesPerSecond)")

            try? await Task.sleep(for: gap)

            // The player clears its request when it stops. Putting this one back after
            // that would leave the home page at the film's rate.
            guard !Task.isCancelled, isStillLoaded(), manager.preferredDisplayCriteria == nil else { return }

            manager.preferredDisplayCriteria = request
            note("asked again")
        }
        #endif
    }

    /// Call when the player lets go of its title.
    static func stopped() {
        task?.cancel()
        task = nil
        checked = nil
    }

    /// Whether a screen at `screen` frames a second shows every frame of the title for the
    /// same length of time. 24 fits 23.976 and 24. 60 fits 29.97, 30, 59.94 and 60, and
    /// does not fit 23.976 or 25.
    static func fits(screen: Int, frameRate: Float) -> Bool {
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
    #endif
}
