//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import Defaults
import SwiftUI

/// What the menus, the keyboard and the mouse do in the player on a Mac.
@MainActor
@Observable
final class GratisMacPlayer {

    static let shared = GratisMacPlayer()

    /// How far apart two clicks can be and still be a double click.
    private static let doubleClick: Duration = .milliseconds(250)
    private static let volumeStep: Double = 5

    private(set) weak var viewState: VideoPlayer.ViewState?
    private(set) weak var session: MediaSession?

    /// A player is on screen. The Playback menu is on only then.
    private(set) var isShowing = false

    @ObservationIgnored
    private var pendingClick: Task<Void, Never>?
    @ObservationIgnored
    private var volumeBeforeMute: Double?
    @ObservationIgnored
    private var closesWindow = false

    private init() {}

    func didAppear(viewState: VideoPlayer.ViewState, session: MediaSession) {
        self.viewState = viewState
        self.session = session
        isShowing = true
        GratisMacAppKit.takeCloseButton(true)
    }

    func didDisappear(session: MediaSession) {
        guard self.session === session || self.session == nil else { return }

        pendingClick?.cancel()
        viewState = nil
        self.session = nil
        isShowing = false
        GratisMacAppKit.showTrafficLights(true)
        GratisMacAppKit.showToolbar(true)
        GratisMacAppKit.takeCloseButton(false)

        if closesWindow {
            closesWindow = false

            // The page behind the player has to be back before the window takes a close.
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                GratisMacAppKit.closeWindow()
            }
        }
    }

    // MARK: Window

    /// Closes the window. A film stops first, so the server knows how far it got.
    func closeWindow() {
        if let session, isShowing {
            closesWindow = true
            session.stop()
        } else {
            GratisMacAppKit.closeWindow()
        }
    }

    // MARK: Mouse

    /// One click plays or pauses. A double click goes in and out of full screen.
    func click() {
        if let viewState, viewState.isPresentingSupplement {
            viewState.selectedSupplementID = nil
            return
        }

        if let pendingClick {
            pendingClick.cancel()
            self.pendingClick = nil
            GratisMacAppKit.toggleFullScreen()
            return
        }

        pendingClick = Task {
            try? await Task.sleep(for: Self.doubleClick)
            guard !Task.isCancelled else { return }

            pendingClick = nil
            playPause()
        }
    }

    // MARK: Playback

    func playPause() {
        guard let session, session.canControlPlayback else { return }

        session.togglePlayPause()

        guard let viewState else { return }

        if session.playbackRequestStatus == .paused {
            viewState.showControls()
        } else if !viewState.isPresentingControls {
            viewState.toastProxy.present(L10n.play, systemName: "play.circle")
        }
    }

    func jump(forward: Bool) {
        guard let session, session.canSeek, let viewState else { return }

        let interval = forward
            ? Defaults[.VideoPlayer.jumpForwardInterval].rawValue
            : Defaults[.VideoPlayer.jumpBackwardInterval].rawValue

        viewState.showProgress()

        if forward {
            viewState.jumpProgressObserver.jumpForward()
        } else {
            viewState.jumpProgressObserver.jumpBackward()
        }

        session.seek(by: forward ? interval : .zero - interval)

        viewState.toastProxy.present(
            Text(interval * viewState.jumpProgressObserver.jumps, format: .minuteSecondsAbbreviated),
            systemName: forward ? "goforward" : "gobackward"
        )
    }

    /// Skip Intro, Skip Recap or Skip Credits, while the button is up.
    func skipSegment() {
        guard let viewState, let action = viewState.overlayActions.first else { return }

        viewState.performOverlayAction(action.id)
    }

    func playNext() {
        guard let session, let next = session.queue?.nextItem else { return }

        session.playNewItem(intent: next)
    }

    func playPrevious() {
        guard let session, let previous = session.queue?.previousItem else { return }

        session.playNewItem(intent: previous)
    }

    func changeRate(by step: Double) {
        guard let session else { return }

        setRate(min(max(session.rate + step, 0.25), 4))
    }

    func setRate(_ rate: Double) {
        guard let session else { return }

        session.rate = rate
        viewState?.toastProxy.present(
            Text(rate, format: .playbackRate),
            systemName: VideoPlayerActionButton.playbackSpeed.systemImage
        )
    }

    func toggleFill() {
        viewState?.toggleAspectFillBehavior()
    }

    /// Escape leaves full screen first and the player after that.
    func escape() {
        if let viewState, viewState.isPresentingSupplement {
            viewState.selectedSupplementID = nil
        } else if GratisMacAppKit.isFullScreen {
            GratisMacAppKit.toggleFullScreen()
        } else {
            // The player leaves the screen when its session stops.
            session?.stop()
        }
    }

    // MARK: Volume

    private var mpv: MPVMediaPlayer? {
        session?.player as? MPVMediaPlayer
    }

    func changeVolume(louder: Bool) {
        guard let mpv else { return }

        setVolume((volumeBeforeMute ?? mpv.player.volume) + (louder ? Self.volumeStep : -Self.volumeStep))
    }

    func toggleMute() {
        guard let mpv else { return }

        if let volume = volumeBeforeMute {
            setVolume(volume)
        } else {
            let volume = mpv.player.volume
            setVolume(0)
            volumeBeforeMute = volume
        }
    }

    private func setVolume(_ volume: Double) {
        let volume = min(max(volume, 0), 100)

        volumeBeforeMute = nil
        mpv?.player.setVolume(volume)
        viewState?.toastProxy.present(
            Text(volume / 100, format: .percent.precision(.fractionLength(0))),
            systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
        )
    }
}

/// Moving the pointer brings the controls up, and the pointer leaves the picture with them.
struct GratisMacPlayerPointer: ViewModifier {

    /// A pointer at rest is reported again when what is under it changes. That is not a move.
    private static let smallestMove: CGFloat = 2

    @Environment(VideoPlayer.ViewState.self)
    private var viewState
    @Environment(MediaSession.self)
    private var session

    @State
    private var lastLocation: CGPoint?

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .onContinuousHover { phase in
                guard case let .active(location) = phase else {
                    lastLocation = nil
                    return
                }

                defer { lastLocation = location }

                guard let lastLocation,
                      hypot(location.x - lastLocation.x, location.y - lastLocation.y) >= Self.smallestMove
                else { return }

                viewState.showControls()
            }
            .onChange(of: viewState.isPresentingControls, initial: true) { _, isPresenting in
                GratisMacAppKit.showTrafficLights(isPresenting)

                if !isPresenting {
                    GratisMacAppKit.hidePointer()
                }
            }
            .onAppear {
                GratisMacAppKit.showToolbar(false)
                GratisMacPlayer.shared.didAppear(viewState: viewState, session: session)
            }
            .onDisappear {
                GratisMacPlayer.shared.didDisappear(session: session)
            }
    }
}
#endif
