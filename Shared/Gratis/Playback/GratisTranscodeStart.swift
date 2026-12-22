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

/// A transcode that MPV starts past the beginning, at a resume point or after Smart Maximum's step down, so that the
/// server starts its transcode once instead of twice.
///
/// Why it started twice. FFmpeg's HLS demuxer, inside MPV, always opens a finished (VOD) playlist at its first segment
/// and seeks to the start only after that. Jellyfin's media playlist always lists the whole title from 0, so MPV asked
/// for the init (`-1.mp4`) and `0.mp4` first. Jellyfin starts its transcode at 0 for an init that is not on disk yet.
/// Then MPV's seek asked for the segment at the start, more than 8 segments past the transcode, and Jellyfin killed it
/// and started again there. No FFmpeg option or playlist tag moves where a VOD playlist opens. `EXT-X-START` and
/// `live_start_index` apply only to live playlists.
///
/// What Gratis does instead. Before MPV opens anything, the app reads the master and media playlists itself and asks
/// the server for the segment that holds the start as soon as its line arrives, while the rest of the media playlist
/// is still on its way. That one request starts the transcode there. The server answers
/// once that segment is written, and the app drops the answer after its headers. The app then writes a copy of the
/// media playlist that starts at that segment, with full addresses, and MPV opens the copy. Its first requests are the
/// init, already on disk from that transcode, and the segment the app asked for. Nothing starts a second time.
///
/// What changes for the person watching. Playback starts at the start of that segment, up to one segment (3 s) before
/// the saved position. MPV keeps the title's own clock (`rebase-start-time=no`). A seek to before the copy's first
/// segment loads the stream again at that point, because MPV cannot reach what the copy leaves out.
///
/// Only for MPV, only for a Jellyfin HLS transcode, and only for a start past the first segment. Direct play and
/// starts from the beginning are unchanged. If any step fails, MPV gets the server's master playlist as before.
@MainActor
enum GratisTranscodeStart {

    /// The copy MPV plays in place of the server's master playlist.
    struct List {

        /// The copy, a file in the app's caches.
        let file: URL
        /// Where the copy starts on the title's clock: the start of the segment that holds the start position.
        let start: Duration
        /// The play time of the copy's first two segments, in seconds, for Smart Maximum's reload check.
        let segments: [Double]
    }

    /// What MPV opens for an item.
    struct Source {

        let url: URL
        let startTime: Duration?
        /// Where the copy starts, or nil when MPV opens the server's address.
        let listStart: Duration?
        /// The play time of the copy's first two segments, in seconds; empty without a copy.
        let segments: [Double]
    }

    private static var lists: [URL: List] = [:]
    private static var playersWithListOptions: Set<ObjectIdentifier> = []

    /// The FFmpeg protocols the copy's segments need. A local playlist is otherwise limited to local files.
    private static let protocols = "file,http,https,tcp,tls,crypto,data"

    /// The User-Agent MPV sends, which the app's own requests send too. Jellyfin names a transcode's files from the
    /// media path, the User-Agent, the device and the play session (`StreamingHelpers.GetOutputFilePath`), so a request
    /// with another User-Agent starts a separate transcode that MPV never reads.
    private nonisolated static let userAgent = GratisPlayback.mpvOptions["user-agent"] ?? "libmpv"

    /// Prepares a copy for an MPV transcode at `url` that starts at `start`. Logs what it did, and never throws: when it
    /// does nothing, MPV opens `url` as before.
    static func prepare(_ url: URL, start: Duration?) async {
        guard isOn, url.lastPathComponent == "master.m3u8", let start, start > .zero else { return }

        let logger = Logger.swiftfin()
        let began = ContinuousClock.now

        do {
            let directory = try directory()
            let built = try await Task.detached(priority: .userInitiated) {
                try await build(master: url, start: start / .seconds(1), directory: directory)
            }.value

            guard let built else {
                logger.notice("Transcode start: \(seconds(start)) s is in the first segment, MPV opens the server's playlist")
                return
            }

            try Task.checkCancellation()
            lists[url] = List(file: built.file, start: .seconds(built.listStart), segments: built.firstSegments)

            logger.notice(
                "Transcode start: list from segment \(built.segment) at \(seconds(.seconds(built.listStart))) s for a start at \(seconds(start)) s. Playlists read in \(seconds(built.playlists)) s, the server answered segment \(built.segment) in \(seconds(built.answer)) s (asked while the playlist was read), \(seconds(began.duration(to: .now))) s in all"
            )
        } catch {
            logger.notice(
                "Transcode start: not prepared (\(describe(error))) after \(seconds(began.duration(to: .now))) s, MPV opens the server's playlist"
            )
        }
    }

    /// What MPV opens for `item`: the copy prepared for it, or the server's address. Sets the two MPV options the copy
    /// needs, and puts them back before anything else is opened.
    static func source(for item: MediaPlayerItem, player: MPVPlayer) -> Source {
        let id = ObjectIdentifier(player)

        guard let list = lists.removeValue(forKey: item.url) else {
            if playersWithListOptions.remove(id) != nil {
                player.setProperty("rebase-start-time", to: "yes")
                player.setProperty("demuxer-lavf-o", to: "")
            }

            return Source(
                url: item.url,
                startTime: item.baseItem.isLiveStream ? nil : item.baseItem.startSeconds,
                listStart: nil,
                segments: []
            )
        }

        playersWithListOptions.insert(id)
        player.setProperty("rebase-start-time", to: "no")
        player.setProperty("demuxer-lavf-o", to: "protocol_whitelist=[\(protocols)]")

        return Source(url: list.file, startTime: nil, listStart: list.start, segments: list.segments)
    }

    // MARK: - The copy

    private struct Built: Sendable {

        let file: URL
        let segment: Int
        let listStart: Double
        let playlists: Duration
        let answer: Duration
        let firstSegments: [Double]
    }

    private struct Segment {

        let info: String
        let duration: Double
        let uri: String
    }

    private enum Failure: Error {

        case noVariant
        case noSegments
        case status(Int)
    }

    /// Reads the playlists, asks for the start's segment and writes the copy. Nil when the start is in the first
    /// segment, where the server's playlist already opens at the right place.
    ///
    /// The media playlist lists every segment of the title with its full query, about 1.2 MB for a film, and the
    /// server takes 2 to 3 s to start a transcode and write a segment. So the playlist is read as it arrives, and the
    /// start's segment is asked for as soon as its line is in, while the rest of the playlist is still on its way.
    private nonisolated static func build(master: URL, start: Double, directory: URL) async throws -> Built? {
        let began = ContinuousClock.now
        let masterText = try await text(master)

        guard let variant = masterText.split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespaces) })
            .first(where: { !$0.isEmpty && !$0.hasPrefix("#") }),
            let media = URL(string: absolute(variant, base: master.absoluteString))
        else { throw Failure.noVariant }

        let base = media.absoluteString
        let (stream, response) = try await URLSession.shared.bytes(for: request(media))
        let mediaStatus = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200 ..< 300).contains(mediaStatus) else {
            stream.task.cancel()
            throw Failure.status(mediaStatus)
        }

        var header: [String] = []
        var segments: [Segment] = []
        var pendingInfo: (line: String, duration: Double)?
        var index: Int?
        var listStart = 0.0
        var answer: Task<Duration, Error>?
        defer { answer?.cancel() }

        for try await raw in stream.lines {
            let line = raw.trimmingCharacters(in: .whitespaces)

            if line.isEmpty || line.hasPrefix("#EXT-X-ENDLIST") {
                continue
            } else if line.hasPrefix("#EXTINF:") {
                let value = line.dropFirst("#EXTINF:".count).prefix { $0 != "," }
                pendingInfo = (line, Double(value) ?? 0)
            } else if line.hasPrefix("#") {
                if segments.isEmpty, pendingInfo == nil {
                    header.append(line)
                }
            } else if let info = pendingInfo {
                let segment = Segment(info: info.line, duration: info.duration, uri: line)
                segments.append(segment)
                pendingInfo = nil

                guard index == nil else { continue }

                if listStart + segment.duration > start {
                    index = segments.count - 1

                    guard segments.count > 1 else {
                        stream.task.cancel()
                        return nil
                    }
                    guard let segmentURL = URL(string: absolute(segment.uri, base: base)) else { throw Failure.noSegments }

                    answer = Task { try await ask(segmentURL) }
                } else {
                    listStart += segment.duration
                }
            }
        }

        let playlists = began.duration(to: .now)

        guard let last = segments.last else { throw Failure.noSegments }

        // A start past the end of the list plays its last segment.
        if index == nil {
            listStart -= last.duration
            index = segments.count - 1

            guard segments.count > 1, let segmentURL = URL(string: absolute(last.uri, base: base)) else { return nil }

            answer = Task { try await ask(segmentURL) }
        }

        guard let index, let answer else { throw Failure.noSegments }

        // The one request that starts the transcode, at the start's segment, made while the playlist was read.
        let answered = try await answer.value

        var copy: [String] = []
        copy.reserveCapacity(header.count + 2 * (segments.count - index) + 1)

        for line in header {
            if line.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") {
                copy.append("#EXT-X-MEDIA-SEQUENCE:\(index)")
            } else if line.hasPrefix("#EXT-X-MAP:") {
                copy.append(mapLine(line, base: base))
            } else {
                copy.append(line)
            }
        }

        for segment in segments[index...] {
            copy.append(segment.info)
            copy.append(absolute(segment.uri, base: base))
        }

        copy.append("#EXT-X-ENDLIST")

        let file = directory.appendingPathComponent("\(UUID().uuidString).m3u8")
        try Data((copy.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)

        return Built(
            file: file,
            segment: index,
            listStart: listStart,
            playlists: playlists,
            answer: answered,
            firstSegments: segments[index...].prefix(2).map(\.duration)
        )
    }

    /// Asks for the segment at `url`, which starts the transcode there. Jellyfin answers once the segment is written,
    /// and its init with it. The body is not needed: MPV reads the segment itself. Returns how long the answer took.
    private nonisolated static func ask(_ url: URL) async throws -> Duration {
        let asked = ContinuousClock.now
        let (bytes, response) = try await URLSession.shared.bytes(for: request(url))
        bytes.task.cancel()
        let answer = asked.duration(to: .now)

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200 ..< 300).contains(status) else { throw Failure.status(status) }

        return answer
    }

    private nonisolated static func text(_ url: URL) async throws -> String {
        let (data, response) = try await URLSession.shared.data(for: request(url))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200 ..< 300).contains(status) else { throw Failure.status(status) }

        return String(decoding: data, as: UTF8.self)
    }

    private nonisolated static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    /// `uri` made absolute against `base` the way FFmpeg does it: a relative address replaces everything after the
    /// last slash of the base's path.
    private nonisolated static func absolute(_ uri: String, base: String) -> String {
        if uri.contains("://") {
            return uri
        }

        let path = base.split(separator: "?", maxSplits: 1).first.map(String.init) ?? base

        if uri.hasPrefix("/") {
            guard let scheme = path.range(of: "://"),
                  let slash = path[scheme.upperBound...].firstIndex(of: "/")
            else { return path + uri }

            return String(path[..<slash]) + uri
        }

        guard let slash = path.lastIndex(of: "/") else { return uri }

        return String(path[...slash]) + uri
    }

    /// The `EXT-X-MAP` line with its `URI` made absolute.
    private nonisolated static func mapLine(_ line: String, base: String) -> String {
        guard let open = line.range(of: "URI=\""),
              let close = line[open.upperBound...].firstIndex(of: "\"")
        else { return line }

        let uri = String(line[open.upperBound ..< close])

        return String(line[..<open.upperBound]) + absolute(uri, base: base) + String(line[close...])
    }

    // MARK: - Housekeeping

    /// The folder for the copies. Copies from earlier plays are removed: MPV reads a finished playlist once, when it
    /// opens it.
    private static func directory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("GratisTranscodeStart", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        lists.removeAll()

        return directory
    }

    private static var isOn: Bool {
        #if DEBUG
        // `-GratisDebugTranscodeStartOff YES` gives MPV the server's playlist as before, to compare the two in one build.
        if UserDefaults.standard.bool(forKey: "GratisDebugTranscodeStartOff") {
            return false
        }
        #endif

        return GratisPlayback.transcodeStartsOnce
    }

    private nonisolated static func seconds(_ duration: Duration) -> String {
        String(format: "%.2f", duration / .seconds(1))
    }

    private nonisolated static func describe(_ error: Error) -> String {
        switch error {
        case let failure as Failure:
            switch failure {
            case .noVariant: "no variant in the master playlist"
            case .noSegments: "no segments in the media playlist"
            case let .status(code): "HTTP \(code)"
            }

        case is CancellationError:
            "cancelled"

        case let error as URLError:
            "URL error \(error.code.rawValue)"

        default:
            "\(type(of: error))"
        }
    }
}
