//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if os(tvOS)
import UIKit

/// Keeps Apple TV focus inside the player while it is on screen.
///
/// The player is a full screen cover, and the page behind it stays in the window. With the
/// controls hidden nothing in the player can take focus. When the focus engine then looks for
/// somewhere to put focus, as it does after a focused Skip button leaves, it can find nothing
/// in the player and settle on a button of the page behind. Remote presses then go to that
/// page: Play/Pause does nothing and Select opens whatever has focus there, behind the picture.
///
/// So the player holds a view with nothing to see that can take focus whenever nothing else
/// in the player can. Presses on it travel up to the player as they do with no focus at all.
@MainActor
enum GratisPlayerFocusGuard {

    private weak static var player: UIViewController?
    private weak static var restView: RestView?

    /// Call when the player has appeared. `isNothingElseFocusable` says whether the player has
    /// nothing on screen that can take focus.
    static func playerDidAppear(_ appeared: UIViewController, isNothingElseFocusable: @escaping () -> Bool) {
        guard GratisPlayback.focusStaysInPlayer else { return }

        restView?.removeFromSuperview()

        let rest = RestView(frame: CGRect(x: 0, y: 0, width: 8, height: 8))
        rest.backgroundColor = .clear
        rest.isWanted = isNothingElseFocusable
        appeared.view.addSubview(rest)

        player = appeared
        restView = rest
    }

    /// Call when the player starts to leave or is covered. Focus is free to go back to the page.
    static func playerWillDisappear(_ leaving: UIViewController) {
        guard player === leaving else { return }

        restView?.removeFromSuperview()
        restView = nil
        player = nil
    }

    /// Where focus should rest in this player right now, for `preferredFocusEnvironments`.
    /// `nil` when something else in the player can take focus.
    static func rest(in asking: UIViewController) -> UIFocusEnvironment? {
        guard player === asking, let restView, restView.canBecomeFocused else { return nil }

        return restView
    }

    /// Whether a focus item is inside the player that is up. `nil` when no player is up.
    /// For the debug report.
    static func isInsidePlayer(_ item: UIFocusItem) -> Bool? {
        guard let player else { return nil }

        var environment: UIFocusEnvironment? = item
        var steps = 0

        while let current = environment, steps < 200 {
            if current === player || current === player.view {
                return true
            }

            environment = current.parentFocusEnvironment
            steps += 1
        }

        return false
    }

    /// Whether focus is on the resting view, for the debug report.
    static func isRest(_ item: UIFocusItem) -> Bool {
        item === restView
    }

    private final class RestView: UIView {

        var isWanted: () -> Bool = { false }

        override var canBecomeFocused: Bool {
            isWanted()
        }
    }
}
#endif
