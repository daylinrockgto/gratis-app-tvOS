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

    /// Paused inside an intro, a recap or credits on Apple TV. The Skip button stays up until playback resumes.
    var gratisIsPausedInSegment: Bool {
        #if os(tvOS)
        GratisPlayback.skipStaysUpWhilePaused
            && mediaSession?.playbackRequestStatus == .paused
            && gratisSkip?.isInsideSegment == true
            && overlayActions.isNotEmpty
        #else
        false
        #endif
    }

    /// A pause with only the progress bar up, as after a jump with Left or Right, brings the
    /// full controls up. Every pause inside a segment then looks the same, with the Skip
    /// button above the controls and focused.
    func gratisPauseInSegmentChanged() {
        guard gratisIsPausedInSegment, presentation == .progress else { return }

        showControls()
    }

    /// The Skip button is drawn above the controls, not in its usual corner.
    var gratisDrawsSkipAboveControls: Bool {
        presentation == .controls && gratisIsPausedInSegment
    }

    /// The focus name of a Skip button. The copy above the controls has its own name, so focus
    /// is tracked correctly while one copy leaves and the other arrives.
    func gratisSkipFocusID(_ id: OverlayAction.ID, aboveControls: Bool? = nil) -> String {
        (aboveControls ?? gratisDrawsSkipAboveControls) ? id.focusID + ".aboveControls" : id.focusID
    }

    /// During a pause the Skip button keeps focus, above the controls and in its corner once Back has hidden them.
    private var gratisSkipHoldsFocus: Bool {
        gratisIsPausedInSegment && (presentation == .hidden || presentation == .controls)
    }

    /// Looks after focus when a Skip button comes or goes on Apple TV.
    /// Returns `true` when Gratis handled it and upstream should leave focus alone.
    func gratisUpdateSkipFocus(previousIDs: [OverlayAction.ID]) -> Bool {
        #if os(tvOS)
        guard GratisPlayback.skipStaysUpWhilePaused else { return false }

        if gratisSkipHoldsFocus, isPresentingOverlayActions {
            gratisFocusSkip()
            return true
        }

        // The button above the controls has gone and the controls are still up, as after
        // Play/Pause resumes. Focus goes back to the progress bar, not to the nearest button.
        if presentation == .controls, previousIDs.isNotEmpty, !isPresentingOverlayActions {
            gratisFocusProgress()
            return true
        }
        #endif

        return false
    }

    #if os(tvOS)
    /// A button that is new on screen cannot take focus in the same pass, and the focus engine
    /// makes its own choice when a focused button leaves. So each request is checked again shortly after.
    private func gratisFocusSkip(isRetry: Bool = false, retries: Int = 3) {
        guard gratisSkipHoldsFocus,
              isPresentingOverlayActions,
              let first = overlayActions.first else { return }

        if !isRetry || !isOverlayActionFocused {
            focusCoordinator.focus(gratisSkipFocusID(first.id))
        }

        guard retries > 0 else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.gratisFocusSkip(isRetry: true, retries: retries - 1)
        }
    }

    private func gratisFocusProgress(isRetry: Bool = false, retries: Int = 3) {
        guard presentation == .controls, !isPresentingOverlayActions else { return }

        let target = mediaSession?.item.isLiveStream == true ? Focus.controls : Focus.progress

        if !isRetry || !focusCoordinator.focusedIDs.contains(target) {
            focusCoordinator.focus(target)
        }

        guard retries > 0 else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.gratisFocusProgress(isRetry: true, retries: retries - 1)
        }
    }
    #endif

    /// While the picture plays, a Left or Right press jumps 15 seconds even when the Skip button
    /// is up with focus, and the button stays. In upstream the focused button takes the press
    /// and slides off the screen without a jump. During a pause upstream's way is kept, so the
    /// arrows can push the button away and move around the controls.
    var gratisArrowsJumpPastSkip: Bool {
        #if os(tvOS)
        GratisPlayback.arrowsJumpWithSkipUp
            && isPresentingOverlayActions
            && (presentation == .hidden || presentation == .progress)
            && mediaSession?.playbackRequestStatus != .paused
        #else
        false
        #endif
    }

    #if os(tvOS)
    /// The player has nothing on screen that can take focus: no controls and no Skip button.
    /// `GratisPlayerFocusGuard` then holds focus so it does not land on the page behind.
    var gratisNothingCanTakeFocus: Bool {
        presentation == .hidden && !isPresentingOverlayActions && !isPresentingCloseConfirmation
    }
    #endif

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

        // Paused with the controls up, a Skip button the viewer pushed away stays away,
        // so the arrows can move around the controls.
        if GratisPlayback.skipStaysUpWhilePaused,
           presentation == .controls,
           mediaSession?.playbackRequestStatus == .paused {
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
