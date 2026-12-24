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
/// every title after it until Gratis was started again. Measured on the Apple TV on 2026-12-21 to 2026-12-23.
///
/// The library keeps its request while a stream loads. So MPV stops the last stream and starts to load this address in
/// one turn of the main actor, and waits there. The last stream's connection closes at once, which leaves the link to
/// the new one: pausing the last stream was not enough, the network's own buffers went on filling for 8 s. When the new
/// stream is ready, MPV stops waiting and loads it, again in one turn.
///
/// The address is a port on this device that takes the connection and never answers. MPV gives up on it after its
/// network timeout, 60 s, and the library then drops its request as it did before. A held stream is released to MPV
/// 15 s after its hold began (`GratisHoldLimit`), so MPV waits here for 30 s at most across a step down and its extra
/// step, unless the server has not answered the request for the stream itself.
final class GratisWaitingAddress {

    let url: URL
    private let listener: Int32

    init?() {
        let listener = socket(AF_INET, SOCK_STREAM, 0)
        guard listener >= 0 else { return nil }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = UInt32(INADDR_LOOPBACK).bigEndian

        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isListening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(listener, address, length) == 0
                    && listen(listener, 4) == 0
                    && getsockname(listener, address, &length) == 0
            }
        }

        guard isListening, let url = URL(string: "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))/") else {
            close(listener)
            return nil
        }

        self.listener = listener
        self.url = url
    }

    deinit {
        close(listener)
    }
}

extension MPVMediaPlayer {

    /// Whether MPV stops when it has nothing more to read, before a load plays and while it plays. Off at the start of a
    /// stream whose first segment is already on the device. See `GratisHeldStart`.
    func gratisStopsForCache(_ stops: Bool) {
        player.setProperty("cache-pause", to: stops ? "yes" : "no")
    }
}
