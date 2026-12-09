//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import MPVUI

/// Subtitles Off hides the text and keeps the track selected in the player, so that On shows
/// the line due on screen at once.
///
/// Upstream turns subtitles off by dropping the track in the MPV player library. On selects it
/// again, and the library opens the track's stream again before any line comes back. On
/// 2026-12-08 on the Apple TV the first line came back 1.41 s after On, and lines that were
/// already under way came back part way through.
///
/// Off still clears the menu's choice, what the server is told and the saved preference, as
/// before. Only what is sent to the player changes: the selected track is hidden, not dropped.
/// On, or picking a track, selects it as before and then shows it. A hidden track draws nothing,
/// in the player and in the app's own text layer, which reads the player's text.
@MainActor
enum GratisSubtitleHide {

    /// Apple TV only for now. The phone can hand playback to AirPlay, where the library refuses
    /// to hide a track.
    static var isEnabled: Bool {
        #if os(tvOS)
        true
        #else
        false
        #endif
    }

    /// The roles hidden here, for the debug report.
    private(set) static var hidden: Set<MPVSubtitleRole> = []

    /// Call when the player is handed a title. The library carries a hidden role over to the next
    /// file, so every title starts with both roles shown.
    static func reset(_ player: MPVPlayer) {
        guard isEnabled, !usesExternalPlayback(player) else { return }

        hidden = []

        for role in MPVSubtitleRole.allCases {
            player.setSubtitlesVisible(true, for: role)
        }
    }

    /// Call where a role's track would be dropped. Hides it instead and returns true, or returns
    /// false when nothing is selected to hide or hiding is not possible.
    static func hide(_ role: MPVSubtitleRole, of player: MPVPlayer) -> Bool {
        guard isEnabled, !usesExternalPlayback(player), player.selectedSubtitle(for: role) != nil else { return false }

        if hidden.insert(role).inserted {
            player.setSubtitlesVisible(false, for: role)
        }

        return true
    }

    /// Call after a role's track is selected. Shows it if Off hid it. The selection is sent first,
    /// so a different track never shows the old one's line for a moment.
    static func show(_ role: MPVSubtitleRole, of player: MPVPlayer) {
        guard hidden.remove(role) != nil else { return }

        player.setSubtitlesVisible(true, for: role)
    }

    private static func usesExternalPlayback(_ player: MPVPlayer) -> Bool {
        player.externalPlayback.isActive || player.externalPlayback.isPreparing
    }
}
