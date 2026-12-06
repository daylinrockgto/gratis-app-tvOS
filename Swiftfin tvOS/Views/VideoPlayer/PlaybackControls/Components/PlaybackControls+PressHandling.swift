//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension VideoPlayer.PlaybackControls {

    func handlePressEvent(_ press: VideoPlayer.UIContainerViewController.PressEvent) {
        let isSeekPress = press.type == .leftArrow || press.type == .rightArrow

        // Gratis: a debug switch sends Up and Down to the focus engine untouched, the way a swipe arrives.
        if GratisPlayback.debugArrowsActLikeSwipes, press.type == .upArrow || press.type == .downArrow {
            press.resolve(.fallback)
            return
        }

        // Gratis: a press that brings back the Skip button does nothing else.
        if press.phase == .began, viewState.gratisRemotePress(isSeek: isSeekPress) {
            press.resolve(.handled)
            return
        }

        // Gratis: while the picture plays, Left and Right jump even with the Skip button up.
        // Upstream hands them to the button, which pushes it off the screen.
        let jumpsPastSkip = isSeekPress && viewState.gratisArrowsJumpPastSkip

        // Gratis: with the Skip button focused, Left jumps as the press goes down, not as it ends.
        // On the Apple TV a jump left for the end of the press was sometimes lost: the progress
        // bar came up and nothing jumped. The bar probably takes focus before the press ends.
        if jumpsPastSkip, press.type == .leftArrow, viewState.isOverlayActionFocused {
            if press.phase == .began, mediaSession.canSeek, GratisPlayback.claimLeftJump() {
                jumpBackward()
            }

            press.resolve(.handled)
            return
        }

        if isSeekPress, viewState.isOverlayActionFocused, !jumpsPastSkip {
            press.resolve(.fallback)
            return
        }

        if viewState.presentation == .hidden, viewState.isPresentingOverlayActions, !jumpsPastSkip {
            if isSeekPress {
                press.resolve(.fallback)
                return
            }

            if press.phase == .began {
                viewState.showControls()
                press.resolve(.handled)
                return
            }
        }

        if press.phase == .began,
           isSeekPress,
           mediaSession.canSeek,
           !viewState.isPresentingSupplement,
           viewState.presentation == .hidden || viewState.presentation == .progress || viewState.isProgressBarFocused {
            seekingPress = press.type
            viewState.showProgress()
        }

        // Retain ownership through ended/cancelled, even while the newly shown
        // slider is waiting for the focus engine to process our request.
        if seekingPress == press.type {
            viewState.refreshAutoDismiss()

            switch press.phase {
            case .began:
                if press.type == .rightArrow {
                    startSpeedBoost()
                }

            case .ended:
                if press.type == .rightArrow {
                    stopSpeedBoost(performJump: true)
                } else {
                    jumpBackward()
                }

                seekingPress = nil

            case .cancelled:
                stopSpeedBoost()
                seekingPress = nil

            default:
                break
            }

            press.resolve(.handled)
            return
        }

        if !viewState.isPresentingControls, press.phase == .began {
            viewState.showControls()
            press.resolve(.handled)
            return
        }

        viewState.refreshAutoDismiss()
        press.resolve(.fallback)
    }
}
