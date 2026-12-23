//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import MPVUI

/// Hands MPV from one stream to the next in the same player: a step down, a quality or audio pick, the next episode.
///
/// Why MPV is stopped as it loads, not before. The player library drops its display request when MPV is stopped, and
/// the session waits a few turns of the main actor between stopping one stream and loading the next. In that gap the
/// request was gone, and Gratis asked again 20 ms later. tvOS took the TV from 24 to 60 Hz and back to 24, two mode
/// switches in a row and 6 s without a picture, for a film whose mode never had to change. About half the time tvOS
/// also lost count of the two: its `isDisplayModeSwitchInProgress` stayed true with no switch under way, even after the
/// player closed. The library holds the picture while that is true, so the film stood on its first frame, and so did
/// every title after it until Gratis was started again. Measured on the Apple TV on 2026-12-21 to 2026-12-23. When MPV
/// stops and loads in one turn, the library sees one stream after another and keeps its request.
extension MPVMediaPlayer {

    /// Stops MPV from reading further ahead in a stream that is about to be replaced, so the link is free for the new
    /// one. The picture stays. `gratisReadAhead` puts it back.
    func gratisStopReadingAhead() {
        player.setProperty("cache-secs", to: "0")
        player.setProperty("demuxer-readahead-secs", to: "0")
    }

    /// MPV's reading ahead as the player is configured, for the stream about to load.
    func gratisReadAhead() {
        player.setProperty("cache-secs", to: String(player.configuration.networkCacheDuration / .seconds(1)))
        // MPV's own default, which nothing here changes.
        player.setProperty("demuxer-readahead-secs", to: "1")
    }

    /// Whether MPV waits for a second of film before a load or a seek plays. Off for a stream whose first segment is
    /// already on the device: MPV's sound output takes about 2 s of a 3 s segment at once, what is left is under that
    /// second, and MPV stopped again after its first frame until the next segment was in.
    func gratisWaitsForFilm(_ waits: Bool) {
        player.setProperty("cache-pause-initial", to: waits ? "yes" : "no")
    }
}
