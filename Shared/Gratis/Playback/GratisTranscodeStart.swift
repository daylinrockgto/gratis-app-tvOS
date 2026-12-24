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
///
/// After a step down that a stall caused, the app keeps the answer to that one request instead of dropping it
/// (`hold`, `GratisHeldSegment`): it times the segment as it arrives, and MPV opens the copy only once the segment is in,
/// from a file beside the copy.
///
/// A hold has a limit (`GratisHoldLimit`). At the limit Smart Maximum calls `releaseHold`, and MPV is given the stream
/// at once, as it is given any other: the copy with the segment at the server when the playlists are read, and the
/// server's own playlist when they are not.
///
/// MPV reads the copy with its cache on. A local playlist does not count as a network stream, so with the cache on
/// automatic MPV read only 1 s ahead (seen on the Apple TV on 2026-12-22), too little for a link only just fast enough.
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
        /// The first segment, when the app held the stream until it was in.
        let held: GratisHeldSegment.Arrived?
    }

    /// What MPV opens for an item.
    struct Source {

        let url: URL
        let startTime: Duration?
        /// Where the copy starts, or nil when MPV opens the server's address.
        let listStart: Duration?
        /// The play time of the copy's first two segments, in seconds; empty without a copy.
        let segments: [Double]
        /// The first segment, when the app held the stream until it was in.
        let held: GratisHeldSegment.Arrived?
    }

    /// Set by Smart Maximum for the load that follows a stall's step down, and used by that load only.
    static var hold: GratisHeldSegment.Hold?

    /// What a hold was waiting for when it was released.
    enum Released {

        /// The stream's address: the server has not answered the request for the stream yet. That load goes on without
        /// a hold, and MPV is given the stream when the address is in.
        case address
        /// The playlists or the first segment. They are given up, and MPV is given the stream at once.
        case stream
    }

    /// The held load being prepared.
    private struct Held {

        let id: UUID
        /// Reads the playlists, waits for the first segment and writes the copy.
        let work: Task<Built?, Error>
        var isReleased = false
    }

    private static var held: Held?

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
        // A load that another one replaced leaves the hold to that one.
        guard !Task.isCancelled else { return }

        let hold = hold
        self.hold = nil

        guard isOn, url.lastPathComponent == "master.m3u8", let start, start > .zero else { return }

        let logger = Logger.swiftfin()
        let began = ContinuousClock.now
        let load = UUID()

        defer {
            if held?.id == load {
                held = nil
            }
        }

        do {
            let directory = try directory()
            let work = Task.detached(priority: .userInitiated) {
                try await build(master: url, start: start / .seconds(1), directory: directory, hold: hold, load: load)
            }

            if hold != nil {
                held = Held(id: load, work: work)
            }

            let built = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: {
                work.cancel()
            }

            guard let built else {
                logger.notice("Transcode start: \(seconds(start)) s is in the first segment, MPV opens the server's playlist")
                return
            }

            try Task.checkCancellation()
            lists[url] = List(
                file: built.file,
                start: .seconds(built.listStart),
                segments: built.firstSegments,
                held: built.held
            )

            if built.wasReleased {
                logger.notice(
                    "Transcode start: list from segment \(built.segment) at \(seconds(.seconds(built.listStart))) s for a start at \(seconds(start)) s. The hold was released before segment \(built.segment) was in, so MPV reads it from the server. Playlists read in \(seconds(built.playlists)) s, \(seconds(began.duration(to: .now))) s in all"
                )
                return
            }

            logger.notice(
                "Transcode start: list from segment \(built.segment) at \(seconds(.seconds(built.listStart))) s for a start at \(seconds(start)) s. Playlists read in \(seconds(built.playlists)) s, the server answered segment \(built.segment) in \(seconds(built.answer)) s (asked while the playlist was read), \(seconds(began.duration(to: .now))) s in all"
            )

            if let held = built.held {
                logger.notice(
                    "Transcode start: held until segment \(built.segment) was in: \(held.bytes) bytes, \(String(format: "%.2f", held.seconds)) s from its first byte for \(String(format: "%.2f", held.film)) s of film"
                )
            } else if hold != nil {
                logger.notice("Transcode start: segment \(built.segment) could not be held, MPV reads it itself")
            }
        } catch is GratisHeldSegment.Superseded {
            logger.notice("Transcode start: given up after \(seconds(began.duration(to: .now))) s, a lower quality takes its place")
        } catch {
            if !Task.isCancelled, wasReleased(load) {
                logger.notice(
                    "Transcode start: the hold was released after \(seconds(began.duration(to: .now))) s, before the playlists were read. MPV opens the server's playlist"
                )
            } else {
                logger.notice(
                    "Transcode start: not prepared (\(describe(error))) after \(seconds(began.duration(to: .now))) s, MPV opens the server's playlist"
                )
            }
        }
    }

    /// A load is held: its hold waits for the stream's address, or its playlists or first segment are on their way.
    static var isHolding: Bool {
        hold != nil || held?.isReleased == false
    }

    /// Ends the hold of the load in hand at its limit (`GratisHoldLimit`), and says what it was waiting for. Nil when
    /// nothing is held: the first segment is in, or the load was never held.
    ///
    /// A load that is being prepared gives up what it waits for, so `prepare` returns at once and MPV is given the
    /// stream in the same way as any other. With the playlists read, that is the copy with its first segment at the
    /// server, as for a segment that could not be held. When the server has answered the app's request for that
    /// segment, its transcode runs there and its init is written, so nothing starts again. When it has not, MPV's
    /// request for the init can start the transcode at the beginning, and its request for the segment then starts it
    /// again there. While the playlists are still on their way MPV gets the server's own playlist, as for a copy that
    /// could not be prepared, which starts the server's transcode twice.
    static func releaseHold() -> Released? {
        if hold != nil {
            hold = nil
            return .address
        }

        guard let load = held, !load.isReleased else { return nil }

        held?.isReleased = true
        load.work.cancel()

        return .stream
    }

    private static func wasReleased(_ load: UUID) -> Bool {
        held?.id == load && held?.isReleased == true
    }

    /// What MPV opens for `item`: the copy prepared for it, or the server's address. Sets the two MPV options the copy
    /// needs, and puts them back before anything else is opened.
    static func source(for item: MediaPlayerItem, player: MPVPlayer) -> Source {
        let id = ObjectIdentifier(player)

        guard let list = lists.removeValue(forKey: item.url) else {
            if playersWithListOptions.remove(id) != nil {
                player.setProperty("rebase-start-time", to: "yes")
                player.setProperty("demuxer-lavf-o", to: "")
                player.setProperty("cache", to: player.configuration.cache.mode.rawValue)
            }

            return Source(
                url: item.url,
                startTime: item.baseItem.isLiveStream ? nil : item.baseItem.startSeconds,
                listStart: nil,
                segments: [],
                held: nil
            )
        }

        playersWithListOptions.insert(id)
        player.setProperty("rebase-start-time", to: "no")
        player.setProperty("demuxer-lavf-o", to: "protocol_whitelist=[\(protocols)]")
        player.setProperty("cache", to: "yes")

        return Source(url: list.file, startTime: nil, listStart: list.start, segments: list.segments, held: list.held)
    }

    // MARK: - The copy

    private struct Built: Sendable {

        let file: URL
        let segment: Int
        let listStart: Double
        let playlists: Duration
        let answer: Duration
        let firstSegments: [Double]
        let held: GratisHeldSegment.Arrived?
        /// The hold's limit came before the first segment was in. The copy lists it at the server.
        let wasReleased: Bool
    }

    /// The server's answer to the request that starts the transcode, and the segment itself when the stream is held.
    private struct Answer: Sendable {

        let after: Duration
        var file: String?
        var held: GratisHeldSegment.Arrived?
        /// The hold's limit ended the wait for the answer.
        var wasReleased = false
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
    private nonisolated static func build(
        master: URL,
        start: Double,
        directory: URL,
        hold: GratisHeldSegment.Hold?,
        load: UUID
    ) async throws -> Built? {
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
        var answer: Task<Answer, Error>?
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

                    answer = Task { try await ask(segmentURL, film: segment.duration, directory: directory, hold: hold) }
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

            answer = Task { try await ask(segmentURL, film: last.duration, directory: directory, hold: hold) }
        }

        guard let index, let answer else { throw Failure.noSegments }

        // The one request that starts the transcode, at the start's segment, made while the playlist was read.
        let answered = try await answerOrRelease(answer, load: load)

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

        for (offset, segment) in segments[index...].enumerated() {
            copy.append(segment.info)

            if offset == 0, let file = answered.file {
                copy.append(file)
            } else {
                copy.append(absolute(segment.uri, base: base))
            }
        }

        copy.append("#EXT-X-ENDLIST")

        let file = directory.appendingPathComponent("\(UUID().uuidString).m3u8")
        try Data((copy.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)

        return Built(
            file: file,
            segment: index,
            listStart: listStart,
            playlists: playlists,
            answer: answered.after,
            firstSegments: segments[index...].prefix(2).map(\.duration),
            held: answered.held,
            wasReleased: answered.wasReleased
        )
    }

    /// Waits for the server's answer to the request that starts the transcode. When the hold's limit ends the wait
    /// (`releaseHold`), the copy is written all the same, with the segment at the server: MPV reads it itself.
    private nonisolated static func answerOrRelease(_ answer: Task<Answer, Error>, load: UUID) async throws -> Answer {
        do {
            return try await withTaskCancellationHandler {
                try await answer.value
            } onCancel: {
                answer.cancel()
            }
        } catch let error as GratisHeldSegment.Superseded {
            throw error
        } catch {
            guard await wasReleased(load) else { throw error }

            return Answer(after: .zero, wasReleased: true)
        }
    }

    /// Asks for the segment at `url`, which starts the transcode there. Jellyfin answers once the segment is written,
    /// and its init with it. The body is not needed: MPV reads the segment itself. With `hold`, the body is kept in a
    /// file in `directory` and timed. A download that fails leaves the segment to MPV, as without a hold.
    private nonisolated static func ask(
        _ url: URL,
        film: Double,
        directory: URL,
        hold: GratisHeldSegment.Hold?
    ) async throws -> Answer {
        if let hold {
            // The file keeps the segment's extension, which FFmpeg checks.
            let name = "\(UUID().uuidString).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)"

            do {
                let held = try await GratisHeldSegment.download(
                    request(url),
                    film: film,
                    to: directory.appendingPathComponent(name),
                    hold: hold
                )
                return Answer(after: held.answer, file: name, held: held)
            } catch let error as GratisHeldSegment.Superseded {
                throw error
            } catch {
                try Task.checkCancellation()
            }
        }

        let asked = ContinuousClock.now
        let (bytes, response) = try await URLSession.shared.bytes(for: request(url))
        bytes.task.cancel()
        let answer = asked.duration(to: .now)

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200 ..< 300).contains(status) else { throw Failure.status(status) }

        return Answer(after: answer)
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
