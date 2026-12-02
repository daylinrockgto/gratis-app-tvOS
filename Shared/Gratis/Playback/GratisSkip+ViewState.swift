//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

extension VideoPlayer.ViewState {

    private var gratisSkip: GratisSkipController? {
        mediaSession?.playbackItem?.segments?.gratisSkip
    }

    /// The controls cover the Skip button on Apple TV, so it comes up when they leave.
    /// This also covers an intro at the very start, when the player opens with its controls up.
    func gratisControlsDidHide() {
        #if os(tvOS)
        guard let skip = gratisSkip, skip.isInsideSegment else { return }

        skip.remotePress()
        #endif
    }

    /// Tells the Skip button about a remote press.
    ///
    /// Inside an intro, a recap or credits, a press brings back a Skip button that has
    /// gone away. Returns `true` when the press did only that and should do nothing else.
    /// That happens when nothing else is on screen, so the next Select press skips.
    ///
    /// - Parameters:
    ///   - isSeek: A left or right press. It seeks first and the button returns with the progress bar.
    ///   - canUsePress: `false` for a press that must always do its own job, such as Play/Pause.
    @discardableResult
    func gratisRemotePress(isSeek: Bool = false, canUsePress: Bool = true) -> Bool {
        #if os(tvOS)
        guard let skip = gratisSkip, skip.isInsideSegment else { return false }

        // The button is already up. Keep it up and let the press do its usual job.
        if isPresentingOverlayActions {
            skip.remotePress()
            return false
        }

        if isSeek, presentation == .hidden {
            // Upstream gives left and right to a Skip button that is up. Bring it back after the seek has started.
            DispatchQueue.main.async { [weak self] in
                self?.restoreDismissedOverlayActions()
                skip.remotePress()
            }

            return false
        }

        restoreDismissedOverlayActions()
        skip.remotePress()

        return canUsePress && presentation == .hidden && isPresentingOverlayActions
        #else
        return false
        #endif
    }
}
