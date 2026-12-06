//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import Foundation
import JellyfinAPI

/// Picture quality in Gratis. One setting, used by every title until it is changed.
///
/// Upstream starts on Auto, and a quality picked in the player or on a title's page lasts
/// for that one playback. The next title went back to the setting, which was still Auto.
enum GratisQuality {

    /// What an install starts on. Maximum runs no speed test and asks the server for the
    /// file as it is whenever the device can play it.
    static let initial: PlaybackBitrate = .max

    /// A quality picked in the player or on a title's page becomes the setting.
    /// Music has its own, lower list of bitrates, so a pick there is not kept for films.
    @MainActor
    static func remember(_ bitrate: PlaybackBitrate, for item: BaseItemDto) {
        guard item.mediaType == .video,
              PlaybackBitrate.videoBitrates.contains(bitrate),
              Defaults[.VideoPlayer.Playback.appMaximumBitrate] != bitrate
        else { return }

        Defaults[.VideoPlayer.Playback.appMaximumBitrate] = bitrate
    }

    /// Run when a user's session starts. An install that had Auto stored moves to Maximum,
    /// once for each user. Auto can still be chosen afterwards and is then kept.
    @MainActor
    static func moveStoredAutoToMaximum() {
        guard !Defaults[.VideoPlayer.Playback.gratisQualityMoved] else { return }

        if Defaults[.VideoPlayer.Playback.appMaximumBitrate] == .auto {
            Defaults[.VideoPlayer.Playback.appMaximumBitrate] = initial
        }

        Defaults[.VideoPlayer.Playback.gratisQualityMoved] = true
    }
}
