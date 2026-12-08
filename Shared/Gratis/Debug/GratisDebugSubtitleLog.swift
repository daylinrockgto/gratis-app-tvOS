//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import Foundation
import MPVUI

/// When each subtitle line reached the screen, against when the file says it starts.
///
/// The player hands every change of the text on screen to the app, which draws it. Each
/// change is written here with the device clock and the player's position at that moment.
/// A line that is on time arrives at a position equal to its start in the file. The picture
/// is drawn on the next frame, so the screen is up to one frame later than the position here.
///
/// `gratis.debug.subtitleLog` reads every line of the selected track from the file, then
/// writes the changes and the file's lines to `subtitlelog.json` next to `status.json`.
/// Reading the lines can read the whole file again, so it happens only on that command.
/// `gratis.debug.subtitleLogReset` empties the log.
///
/// Only subtitles made of text come through here. Picture subtitles are drawn by the player.
@MainActor
enum GratisDebugSubtitleLog {

    static let commands = ["subtitleLog", "subtitleLogReset"]

    private static var entries: [[String: Any]] = []
    private static var since = Date().timeIntervalSince1970
    private static let limit = 6000
    private weak static var player: MPVPlayer?
    private static var query: Task<Void, Never>?

    /// The text on screen changed. `snapshot` is nil or empty when the screen was cleared.
    static func changed(_ snapshot: TextSubtitleSnapshot?, player: MPVPlayer) {
        self.player = player

        var entry: [String: Any] = [
            "t": Date().timeIntervalSince1970,
            "position": seconds(player.position),
            "empty": snapshot?.isEmpty ?? true,
            "text": String((snapshot?.text ?? "").prefix(80)),
            "paused": player.isPaused,
            "rate": player.playbackRate,
            "generation": player.generation,
        ]

        if let drift = player.playbackDiagnostics.audioVideoDriftSeconds {
            entry["audioVideoDrift"] = drift
        }

        if let track = player.selectedSubtitle(for: .primary) {
            entry["track"] = track.mpvID
        }

        entries.append(entry)

        if entries.count > limit {
            entries.removeFirst(entries.count - limit)
        }
    }

    static func handle(_ command: String) {
        switch command {
        case "subtitleLog":
            write()

        case "subtitleLogReset":
            entries.removeAll()
            since = Date().timeIntervalSince1970

        default:
            break
        }
    }

    private static func write() {
        query?.cancel()

        // `since` and `asked` bound the stretch of playback the entries cover.
        var result: [String: Any] = [
            "time": Date().timeIntervalSince1970,
            "since": since,
            "asked": Date().timeIntervalSince1970,
            "entries": entries,
        ]

        guard let player else {
            result["cueError"] = "no player has drawn a subtitle"
            GratisDebugRequest.write(result, to: "subtitlelog.json")
            return
        }

        result["position"] = seconds(player.position)
        result["tracks"] = player.subtitleTracks.map { track in
            [
                "id": track.mpvID,
                "codec": track.codec ?? "",
                "language": track.language ?? "",
                "selected": track.isSelected,
                "external": track.isExternal,
                "text": track.subtitleCapabilities?.supportsLiveText == true,
            ] as [String: Any]
        }

        guard let track = player.selectedSubtitle(for: .primary) else {
            result["cueError"] = "no subtitle track is selected"
            GratisDebugRequest.write(result, to: "subtitlelog.json")
            return
        }

        result["track"] = track.mpvID

        query = Task {
            do {
                let lines = try await player.textSubtitleSnapshots(for: track.id)

                result["cues"] = lines.map { line in
                    [
                        "start": seconds(line.startTime),
                        "end": seconds(line.endTime),
                        "text": String(line.snapshot.text.prefix(80)),
                    ] as [String: Any]
                }
            } catch {
                result["cueError"] = "the lines of the track could not be read: \(type(of: error))"
            }

            guard !Task.isCancelled else { return }

            result["time"] = Date().timeIntervalSince1970
            GratisDebugRequest.write(result, to: "subtitlelog.json")
        }
    }

    private static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }
}
#endif
