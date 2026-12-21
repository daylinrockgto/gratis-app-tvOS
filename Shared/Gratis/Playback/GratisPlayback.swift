//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI

/// How Gratis plays. Upstream files ask this type so the rules stay in one place.
enum GratisPlayback {

    /// Segments that offer Skip. Upstream offers intros and credits only.
    static let skippableSegments: Set<MediaSegmentType> = [.intro, .recap, .outro]

    /// The server chooses the subtitle track for every item. It knows the account's
    /// subtitle mode and language. The previous episode's track and the Apple TV's
    /// caption settings do not override it. A track picked in the player still wins
    /// for the item being watched.
    static let subtitlesFollowServer = true

    /// On Apple TV, Play/Pause with the controls hidden pauses on the first press and brings
    /// the controls up with it. The Gratis Android TV app and Apple's own player do the same.
    /// Upstream only brings the controls up, and a second press pauses.
    static let playPausePausesWithControlsHidden = true

    /// On Apple TV, a pause inside an intro, a recap or credits keeps the Skip button on screen
    /// with focus. With the controls up it sits above them. Select then skips and carries on
    /// playing. The Gratis Android TV app does the same. Upstream hides the button behind the controls.
    static let skipStaysUpWhilePaused = true

    /// On Apple TV, Left and Right jump 15 seconds while the picture plays, also when the Skip
    /// button is up with focus. Upstream gives those presses to the button, which pushes it off
    /// the screen, so the first press of a jump is lost. Found with real remote presses.
    static let arrowsJumpWithSkipUp = true

    /// One Left press with the Skip button focused can reach the player twice: as the press
    /// itself and as a move the button hands over. The first to arrive claims the jump and the
    /// other does nothing, so one press is one jump. Two real presses are never this close.
    @MainActor
    static func claimLeftJump() -> Bool {
        if let last = lastLeftJump, Date.now.timeIntervalSince(last) < 0.2 {
            return false
        }

        lastLeftJump = .now
        return true
    }

    @MainActor
    private static var lastLeftJump: Date?

    /// An MPV transcode that starts past the beginning, at a resume point or after Smart Maximum's step down, makes
    /// the server start its transcode once instead of twice. MPV plays a copy of the media playlist that starts at
    /// the segment holding the start. See `GratisTranscodeStart`.
    static let transcodeStartsOnce = true

    /// While the next stream for a playing title is prepared, MPV stops reading ahead on the old one, so the old one
    /// does not share the link with the new playlists and first segment. See `GratisReadHold`.
    static let holdsReadsWhilePreparing = true

    /// On Apple TV, focus stays inside the player while it is up. The player is a full screen
    /// cover, and when a focused Skip button left with nothing else on screen the focus engine
    /// could pick a button on the page behind. Play/Pause then did nothing and Select opened
    /// that button. Found with real remote presses.
    static let focusStaysInPlayer = true

    /// On Apple TV the player works for a thumb on the touch surface as well as for presses.
    /// See `GratisPlayerTouch`.
    static let swipesWorkInPlayer = true

    /// A pan on the paused progress bar that ends within this many seconds of where it began
    /// was a twitch, not a scrub.
    static let scrubTwitchSeconds: Double = 2

    /// A pan starts a scrub only when it is this many times more sideways than up or down.
    /// Upstream takes any pan that is more sideways than not, so a swipe up towards the
    /// buttons that leans a little started a scrub, and a scrub hides the buttons.
    static let scrubSidewaysRatio: CGFloat = 2

    /// How far the progress bar's focus area reaches above and below the bar. The bar is drawn
    /// 14 points tall. The focus engine moves on when a swipe leaves the focused thing, so a
    /// thing that thin lost focus to the lightest touch.
    static let progressFocusOutset: CGFloat = 24

    /// A debug launch flag, `-GratisDebugArrowsAsSwipes YES`, hands Up and Down straight to the
    /// focus engine, which is how a swipe arrives. No tool here can swipe, so this is how the
    /// swipe paths are exercised with real presses. Always off in a release build.
    static var debugArrowsActLikeSwipes: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "GratisDebugArrowsAsSwipes")
        #else
        false
        #endif
    }

    /// Extra options for the MPV player.
    ///
    /// MPV keeps each stretch of the file it has read and joins two of them when playback
    /// runs from one into the next. After Skip and a jump back, playback froze at that join.
    /// With this off MPV keeps one stretch, and a jump back reads from the server again.
    static let mpvOptions: [String: String] = ["demuxer-seekable-cache": "no"]

    /// How long the Skip button stays up after a segment starts or a remote press.
    static let skipPromptDuration: Duration = .seconds(8)

    /// The segment to offer at a position. The server's segments can overlap, such as a recap
    /// that contains the intro. The one that skips furthest wins, so one press clears both.
    static func segment(in segments: [MediaSegment], at position: Duration, duration: Duration?) -> MediaSegment? {
        segments
            .compactMap { segment in
                segment.skipTarget(at: position, duration: duration).map { (segment: segment, target: $0) }
            }
            .max { $0.target < $1.target }?
            .segment
    }

    static func skipTitle(for type: MediaSegmentType) -> String {
        switch type {
        case .intro:
            L10n.skipIntro
        case .recap:
            L10n.skipRecap
        case .outro:
            L10n.skipCredits
        default:
            L10n.skip
        }
    }

    /// Skip pressed during a pause carries on playing from where it lands.
    @MainActor
    static func resumeAfterSkip(_ mediaSession: MediaSession) {
        #if os(tvOS)
        guard skipStaysUpWhilePaused, mediaSession.playbackRequestStatus == .paused else { return }

        mediaSession.setPlaybackRequestStatus(status: .playing)
        #endif
    }

    /// Credits skip by themselves on an episode when another episode will follow.
    /// Films keep their credits and only offer Skip.
    @MainActor
    static func skipsByItself(_ segment: MediaSegment, in mediaSession: MediaSession) -> Bool {
        segment.type == .outro
            && mediaSession.item.type == .episode
            && mediaSession.queue?.hasNextItem == true
            && mediaSession.userSession.userData.configuration?.enableNextEpisodeAutoPlay == true
    }
}
