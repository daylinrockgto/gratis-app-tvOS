//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import MPVUI

#if os(tvOS)
import AVFAudio
import Logging
import Observation
#endif

/// On Apple TV, asks tvOS to send as many channels as the track has.
///
/// The MPV player hands Dolby Digital and Dolby Digital Plus to Apple's own player whole,
/// and that player sets the number of channels tvOS sends. Every other format is decoded
/// in the app to plain PCM: AAC, DTS, DTS-HD, TrueHD, Opus and FLAC. For those nobody
/// asked tvOS for a channel count, because upstream runs the audio session itself and
/// tells MPV to leave it alone. tvOS then kept the count the last Dolby title left behind.
/// A 7.1 film played after a stereo title, or first after the Apple TV restarted, went out
/// as 2 channels. Found on the Apple TV on 2026-12-04 from what tvOS reports.
///
/// So when the MPV player reports sound it decodes itself, Gratis asks tvOS for that
/// track's channel count, up to the most the route can carry.
@MainActor
enum GratisAudioChannels {

    /// Follows the sound of the item this player is loading. Call once for each load.
    static func follow(_ player: MPVPlayer) {
        #if os(tvOS)
        generation += 1
        lastMatched = nil
        track(player, generation)
        #endif
    }

    /// The number of channels in one of MPV's layout names, such as `stereo`, `5.1(side)` or `7.1`.
    nonisolated static func channelCount(of layout: String?) -> Int? {
        guard var name = layout?.lowercased(), !name.isEmpty else { return nil }

        if let bracket = name.firstIndex(of: "(") {
            name = String(name[..<bracket])
        }

        let named = ["mono": 1, "stereo": 2, "downmix": 2, "quad": 4, "hexagonal": 6, "octagonal": 8, "cube": 8]

        if let count = named[name] {
            return count
        }

        // A layout spelled as its speakers, such as fl-fr-fc-lfe.
        if name.contains("-") {
            return name.split(separator: "-").count
        }

        // 5.1 is five and one. 7.1.4 is seven, one and four.
        let parts = name.split(separator: ".").map { Int($0) }

        guard !parts.isEmpty, !parts.contains(nil) else { return nil }

        return parts.compactMap(\.self).reduce(0, +)
    }

    #if os(tvOS)
    private static var generation = 0
    private static var lastMatched: String?

    private static func track(_ player: MPVPlayer, _ wanted: Int) {
        guard wanted == generation else { return }

        withObservationTracking {
            match(player.playbackDiagnostics.audio)
        } onChange: { [weak player] in
            Task { @MainActor in
                guard let player else { return }

                track(player, wanted)
            }
        }
    }

    private static func match(_ audio: MPVAudioStatus) {
        // Dolby sound goes to Apple's player whole, and that player sets the count itself.
        guard audio.nativePath == "sample-buffer",
              let layout = audio.outputChannels,
              layout != lastMatched,
              let channels = channelCount(of: layout) else { return }

        let session = AVAudioSession.sharedInstance()
        let count = min(channels, session.maximumOutputNumberOfChannels)

        guard count > 0 else { return }

        do {
            if session.outputNumberOfChannels != count || session.preferredOutputNumberOfChannels != count {
                try session.setPreferredOutputNumberOfChannels(count)
            }

            lastMatched = layout
        } catch {
            // Not marked as matched, so the next report from the player tries again.
            Logger.swiftfin().warning("Gratis could not ask tvOS for \(count) channels: \(error.localizedDescription)")
        }
    }
    #endif
}
