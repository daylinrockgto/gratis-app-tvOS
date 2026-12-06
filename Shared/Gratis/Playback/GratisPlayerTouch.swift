//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if os(tvOS)
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// What the player does for a thumb on the remote's touch surface, and where focus starts.
///
/// Upstream's player was built around presses. A swipe moves focus without any press, so
/// three things went wrong for a viewer who swipes.
///
/// - With only the progress bar up, a swipe up or down found nothing to move to and did
///   nothing. Only a press brought the buttons up. Now a swipe that finds nothing brings up
///   the full controls, as a press does.
/// - The controls timed out while the thumb was still moving, because only presses and the
///   first touch counted. Now a moving thumb keeps them up.
/// - The player opened with focus on the first action button, not on the progress bar, so
///   the first Select changed the picture's fill. Now it opens on the bar.
@MainActor
enum GratisPlayerTouch {

    private weak static var player: VideoPlayer.UIContainerViewController?
    private weak static var watcher: Watcher?
    private static var observers: [NSObjectProtocol] = []
    private static var isOpening = false
    private static var openingDeadline: CFTimeInterval = 0

    static func playerDidAppear(_ appeared: VideoPlayer.UIContainerViewController, isFirstAppearance: Bool) {
        guard GratisPlayback.swipesWorkInPlayer else { return }

        stop()

        let watcher = Watcher { [weak appeared] in
            appeared?.viewState.gratisThumbMoved()
        }

        appeared.view.addGestureRecognizer(watcher)

        player = appeared
        self.watcher = watcher
        isOpening = isFirstAppearance
        note("player appeared, first time \(isFirstAppearance)")

        observers = [
            NotificationCenter.default.addObserver(
                forName: UIFocusSystem.movementDidFailNotification,
                object: nil,
                queue: .main
            ) { notification in
                let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext
                let heading = context?.focusHeading ?? []

                MainActor.assumeIsolated {
                    movementFailed(heading)
                }
            },
            NotificationCenter.default.addObserver(
                forName: UIFocusSystem.didUpdateNotification,
                object: nil,
                queue: .main
            ) { notification in
                let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext
                let heading = context?.focusHeading ?? []

                MainActor.assumeIsolated {
                    focusMoved(heading)
                }
            },
        ]
    }

    static func playerWillDisappear(_ leaving: VideoPlayer.UIContainerViewController) {
        guard player === leaving else { return }

        stop()
    }

    private static func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []

        if let watcher {
            watcher.view?.removeGestureRecognizer(watcher)
        }

        watcher = nil
        player = nil
        isOpening = false
        openingDeadline = 0
    }

    /// A line in the debug focus log. Nothing in a release build.
    static func note(_ text: @autoclosure () -> String) {
        #if DEBUG
        GratisDebugFocusLog.note(text())
        #endif
    }

    /// The focus engine was asked to move and found nowhere to go.
    private static func movementFailed(_ heading: UIFocusHeading) {
        note("a move found nothing, heading \(heading.rawValue)")

        guard let viewState = player?.viewState,
              heading.contains(.up) || heading.contains(.down)
        else { return }

        viewState.gratisVerticalMoveFoundNothing()
    }

    /// The first time focus lands in the player it goes to the progress bar. The request is
    /// repeated, because a bar that is new on screen does not take focus at once.
    /// It stops as soon as the viewer moves focus, so a viewer who goes to the buttons stays there.
    private static func focusMoved(_ heading: UIFocusHeading) {
        guard let viewState = player?.viewState else { return }

        if !heading.isEmpty {
            // A move with a heading is the viewer's.
            isOpening = false
            openingDeadline = 0
            return
        }

        guard isOpening else { return }

        isOpening = false
        // The bar cannot take focus until the stream can seek, which can be seconds after the
        // player appears. The controls hide after ten seconds, and that ends the asking too.
        openingDeadline = CACurrentMediaTime() + 12
        note("first focus landed, asking for the bar")
        viewState.gratisFocusBarOnOpen()
    }

    /// Whether the player is still settling its first focus.
    static var isSettlingFirstFocus: Bool {
        CACurrentMediaTime() < openingDeadline
    }

    /// Sees the thumb on the touch surface and recognizes nothing. It never changes state
    /// itself, so it never ends, cancels or delays anything else.
    private final class Watcher: UIGestureRecognizer {

        private let onMove: () -> Void
        private var lastMove: CFTimeInterval = 0

        init(onMove: @escaping () -> Void) {
            self.onMove = onMove

            super.init(target: nil, action: nil)

            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            allowedPressTypes = []
        }

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            let now = CACurrentMediaTime()
            guard now - lastMove > 0.25 else { return }

            lastMove = now
            onMove()
        }
    }
}

extension VideoPlayer.ViewState {

    /// The thumb is moving on the touch surface, so the viewer is busy with the controls.
    func gratisThumbMoved() {
        guard presentation != .hidden else { return }

        refreshAutoDismiss()
    }

    /// A swipe or press up or down found nothing to move to. With only the progress bar up,
    /// that is a viewer looking for the buttons.
    func gratisVerticalMoveFoundNothing() {
        guard presentation == .progress, !isScrubbing, !isGestureLocked else { return }

        showControls()
    }

    /// The player opens with focus on the progress bar. A bar that is new on screen cannot
    /// take focus until the stream can seek, so the request is repeated until it holds, the
    /// viewer moves focus or the controls leave.
    func gratisFocusBarOnOpen() {
        guard GratisPlayerTouch.isSettlingFirstFocus,
              presentation == .controls,
              !isPresentingOverlayActions,
              !isPresentingSupplement,
              !isScrubbing
        else { return }

        let target = mediaSession?.item.isLiveStream == true ? Focus.controls : Focus.progress

        guard !focusCoordinator.focusedIDs.contains(target) else { return }

        GratisPlayerTouch.note("ask for \(target)")
        focusCoordinator.focus(target)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.gratisFocusBarOnOpen()
        }
    }

    /// A pan on the progress bar during a pause starts a scrub, which hides the buttons until
    /// Select or Back. A pan that ends where it began was a twitch of the thumb, not a scrub,
    /// so the buttons come back.
    func gratisScrubPanEnded() {
        guard GratisPlayback.swipesWorkInPlayer,
              isScrubbing,
              let origin = scrubOriginSeconds,
              abs((scrubbedSeconds - origin).seconds) < GratisPlayback.scrubTwitchSeconds
        else { return }

        cancelScrub()
    }
}

// MARK: - A taller focus area for the progress bar

extension EnvironmentValues {

    /// How far the progress bar's focus area reaches above and below what is drawn.
    @Entry
    var gratisSliderFocusOutset: CGFloat = 0
}
#endif
