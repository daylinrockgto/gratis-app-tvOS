//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// The order MPV asks the server to transcode video in. The server encodes the first codec it can, so HEVC comes
/// first: at the same bitrate, as after a Smart Maximum step down, it looks better than H.264. H.264 stays as the
/// fallback.
///
/// Debug builds only: the launch argument `-GratisDebugH264First YES` puts H.264 first, as upstream had it, so a test
/// on the Apple TV can compare start times of the two on the same boot.
enum GratisTranscodeCodecs {

    static var mpv: [VideoCodec] {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "GratisDebugH264First") {
            return [.h264, .hevc]
        }
        #endif
        return [.hevc, .h264]
    }
}
