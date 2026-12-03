//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import Foundation
import JellyfinAPI
import Observation

/// Decides when the Skip button shows and when credits skip by themselves.
///
/// The button comes up when playback enters an intro, a recap or credits, goes away
/// after a few seconds and comes back on any remote press while the segment lasts.
/// `MediaSegmentObserver` owns one of these for each item and still builds the button.
@MainActor
@Observable
final class GratisSkipController {

    /// The segment whose Skip button is up.
    private(set) var promptedSegmentID: String?

    @ObservationIgnored
    private var currentSegmentID: String?
    @ObservationIgnored
    private var skippedSegmentIDs: Set<String> = []
    @ObservationIgnored
    private var wantsPrompt = false
    @ObservationIgnored
    private var hideTask: AnyCancellable?
    @ObservationIgnored
    private weak var mediaSession: MediaSession?
    @ObservationIgnored
    private var segments: () -> [MediaSegment] = { [] }

    var isInsideSegment: Bool {
        currentSegmentID != nil
    }

    func isOffering(_ segment: MediaSegment) -> Bool {
        #if os(tvOS)
        // A pause holds the button up for as long as it lasts.
        promptedSegmentID == segment.id
            || (GratisPlayback.skipStaysUpWhilePaused && mediaSession?.playbackRequestStatus == .paused)
        #else
        // iPhone and iPad have no remote to bring the button back, so it stays up.
        true
        #endif
    }

    func observe(_ mediaSession: MediaSession, segments: @escaping () -> [MediaSegment]) -> AnyCancellable {
        self.mediaSession = mediaSession
        self.segments = segments

        let events = mediaSession.playbackEvents.sink { [weak self] event in
            switch event {
            case .positionChanged, .seekCompleted:
                self?.update()
            case .seekRequested:
                break
            }
        }

        return AnyCancellable { [self] in
            MainActor.assumeIsolated {
                events.cancel()
                hideTask = nil
                promptedSegmentID = nil
                currentSegmentID = nil
                wantsPrompt = false
                self.mediaSession = nil
                self.segments = { [] }
            }
        }
    }

    /// Follows playback into and out of segments. Called on every position change.
    func update() {
        guard let mediaSession, !mediaSession.isSeeking else { return }

        let segment = currentSegment(in: mediaSession)
        let didEnter = segment?.id != currentSegmentID

        currentSegmentID = segment?.id

        guard let segment else {
            wantsPrompt = false
            hidePrompt()
            return
        }

        // Checked on every update, because the next episode can load after the credits start.
        if !skippedSegmentIDs.contains(segment.id),
           GratisPlayback.skipsByItself(segment, in: mediaSession),
           let target = skipTarget(of: segment, in: mediaSession) {
            // Once only. Credits the viewer seeks back into play, with Skip on offer.
            skippedSegmentIDs.insert(segment.id)
            hidePrompt()
            mediaSession.seek(to: target)
            return
        }

        if didEnter || wantsPrompt {
            wantsPrompt = false
            showPrompt(for: segment)
        }
    }

    /// Any remote press brings the button back while a segment lasts.
    func remotePress() {
        wantsPrompt = true
        update()
    }

    private func currentSegment(in mediaSession: MediaSession) -> MediaSegment? {
        guard mediaSession.state == .playback, mediaSession.canSeek else { return nil }

        return GratisPlayback.segment(
            in: segments(),
            at: mediaSession.seconds,
            duration: mediaSession.playbackState.duration ?? mediaSession.item.runtime
        )
    }

    private func skipTarget(of segment: MediaSegment, in mediaSession: MediaSession) -> Duration? {
        segment.skipTarget(
            at: mediaSession.seconds,
            duration: mediaSession.playbackState.duration ?? mediaSession.item.runtime
        )
    }

    private func showPrompt(for segment: MediaSegment) {
        promptedSegmentID = segment.id

        hideTask = Task { [weak self] in
            do {
                try await Task.sleep(for: GratisPlayback.skipPromptDuration)
            } catch {
                return
            }

            self?.promptedSegmentID = nil
        }
        .asAnyCancellable()
    }

    private func hidePrompt() {
        hideTask = nil

        if promptedSegmentID != nil {
            promptedSegmentID = nil
        }
    }
}
