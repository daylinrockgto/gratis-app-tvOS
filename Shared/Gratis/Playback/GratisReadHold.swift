//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Logging
import MPVUI

/// Stops MPV reading ahead on the stream it has loaded while the app prepares the next one for the same session:
/// Smart Maximum's step down, a new quality, or a reload at another position.
///
/// Why. The session pauses the old stream and stops it only once the next item is resolved. Until then MPV's demuxer
/// keeps filling its cache, up to 128 MB, on the same link the app now needs for the new playlists and the first
/// segment. On the Apple TV on 2026-12-21, at the test relay's limit, the old direct-play stream went on downloading
/// for about 7 s after each step down, and the 1.26 MB transcode playlist took 4.0 to 5.4 s instead of about 1.6 s.
///
/// How. The hold sets `demuxer-max-bytes` to 1 byte. Past that limit mpv's demuxer stops prefetching and reads only
/// when a stream has no packet left at all (`demux.c`, `read_packet`), and it takes a changed limit at once
/// (`thread_work` reads changed options on every pass). Nothing is stopped or unloaded, so the display request and
/// the picture on screen stay as they are. The next load puts the configured limit back before MPV opens anything.
@MainActor
enum GratisReadHold {

    private static var held: Set<ObjectIdentifier> = []

    /// Holds the stream `player` has loaded.
    static func hold(_ player: MPVPlayer) {
        guard isOn else { return }

        held.insert(ObjectIdentifier(player))
        player.setProperty("demuxer-max-bytes", to: "1")
        Logger.swiftfin().notice("Read hold: the old stream stops reading ahead while the next one is prepared")
    }

    /// Puts back the configured limit, if `player` is held. Call before every load.
    static func release(_ player: MPVPlayer) {
        guard held.remove(ObjectIdentifier(player)) != nil else { return }

        player.setProperty("demuxer-max-bytes", to: String(player.configuration.cache.maximumBytes))
    }

    private static var isOn: Bool {
        #if DEBUG
        // `-GratisDebugReadHoldOff YES` lets the old stream read on, to compare the two in one build.
        if UserDefaults.standard.bool(forKey: "GratisDebugReadHoldOff") {
            return false
        }
        #endif

        return GratisPlayback.holdsReadsWhilePreparing
    }
}
