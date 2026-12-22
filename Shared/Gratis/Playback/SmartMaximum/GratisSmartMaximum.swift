//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import AVFoundation
import Combine
import Defaults
import Foundation
import Logging
import Observation

/// Smart Maximum for one playback session: counts rebuffers on either player and steps the quality down when the
/// stream is actually stalling. The rules are in `GratisSmartMaximumRules.swift`.
///
/// - MPV (most playback): the session's buffering flag is MPV's `paused-for-cache`; `cache-buffering-state` is the
///   resume progress; the cache's input rate is the throughput.
/// - AVPlayer (AC-3 and E-AC-3 Spatial Audio): the session's buffering flag (waiting to minimise stalls), plus the
///   item's `playbackStalledNotification` and `isPlaybackLikelyToKeepUp` going false while the player wants to play
///   and is not playing. The access log's `observedBitrate` is the throughput.
///
/// A step down stores a ceiling for this device (12 hours), then resolves the current item again at the current
/// position, the same path a quality pick in the player takes, without changing the user's setting. The player shows
/// a note from the step down until the new stream plays, 20 s at most.
///
/// After a step down that a stall caused, the new stream's first two segments are timed as they arrive (MPV only,
/// from the playlist copy `GratisTranscodeStart` wrote). One that takes longer than 90 percent of its play time to
/// arrive takes the next step at once, once per stall. The rule is `GratisReloadCheck`.
@MainActor
@Observable
final class GratisSmartMaximum {

    /// Goes up by one at each step down.
    private(set) var stepDowns = 0
    /// True from a step down until the new stream plays, 20 s at most. The player shows its note while it is true.
    private(set) var isAdjusting = false

    /// The step down being waited on: when its stall began and when it stepped down, for the log.
    @ObservationIgnored
    private var adjusting: (stallBegan: TimeInterval, steppedAt: TimeInterval, newLoad: Bool)?
    @ObservationIgnored
    private var noteLimit: Task<Void, Never>?

    /// When the current load began, for the first frame's log line.
    @ObservationIgnored
    private var loadBeganAt: TimeInterval?

    @ObservationIgnored
    private var counter = GratisRebufferCounter()

    /// The reload check. Due: a stall's step down is waiting for its new stream, with when that stall began. Pending:
    /// that stream's load began and waits for MPV to say what it opened. Then the check runs on the cache's reports.
    @ObservationIgnored
    private var reloadCheckDue: TimeInterval?
    @ObservationIgnored
    private var reloadCheckPending: TimeInterval?
    @ObservationIgnored
    private var reloadCheck: (check: GratisReloadCheck, stallBegan: TimeInterval)?
    @ObservationIgnored
    private var reloadTick: Task<Void, Never>?
    /// MPV's last cache report: the end of the cached media on the title's clock, and the bytes in the cache.
    @ObservationIgnored
    private var lastCache: (end: Double?, bytes: Int64?) = (nil, nil)
    @ObservationIgnored
    private weak var session: MediaSession?
    @ObservationIgnored
    private var lastState = PlaybackState()

    /// MPV's cache input rate, in bits per second, with the time it was read.
    @ObservationIgnored
    private var mpvRates: [(at: TimeInterval, bitsPerSecond: Int)] = []

    @ObservationIgnored
    private weak var avItem: AVPlayerItem?
    @ObservationIgnored
    private var avStalled = false
    @ObservationIgnored
    private var avLikelyToKeepUp = true
    @ObservationIgnored
    private var avObservations: Set<AnyCancellable> = []

    /// Re-checks a rebuffer that is still going, since a stalled player may send no updates.
    @ObservationIgnored
    private var tick: Task<Void, Never>?

    @ObservationIgnored
    private let logger = Logger.swiftfin()

    private var now: TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    // MARK: - From MediaSession

    /// A new stream is loading for `session`.
    func loadBegan(in session: MediaSession) {
        self.session = session
        counter.loadBegan(at: now)
        loadBeganAt = now
        adjusting?.newLoad = true
        mpvRates = []
        avStalled = false
        avLikelyToKeepUp = true
        lastState = PlaybackState()
        detachAV()
        tick?.cancel()
        tick = nil
        reloadCheckPending = reloadCheckDue
        reloadCheckDue = nil
        reloadCheck = nil
        reloadTick?.cancel()
        reloadTick = nil
        lastCache = (nil, nil)
    }

    /// What MPV opened for the load that just began: where its list starts on the title's clock, and its first
    /// segments' play time, from `GratisTranscodeStart`'s copy. Starts the reload check when a step down waits on one.
    func streamList(start: Duration?, segments: [Double]) {
        guard let stallBegan = reloadCheckPending else { return }

        reloadCheckPending = nil

        let playing = GratisSmartMaximumRules.playing(
            capSent: GratisQualityCap.lastSent,
            sourceBitrate: session?.playbackItem?.mediaSource.bitrate
        )

        guard let start,
              let check = GratisReloadCheck(listStart: start / .seconds(1), segments: segments, bitsPerSecond: playing)
        else {
            logger.notice("Smart Maximum: the new stream is not timed (no playlist copy to read its segments from)")
            return
        }

        reloadCheck = (check, stallBegan)
        // Only the new stream's own cache reports count.
        lastCache = (nil, nil)
        logger.info(
            "Smart Maximum: timing the new stream's first \(check.segments.count) segments, from \(String(format: "%.2f", check.listStart)) s, at \(playing.map(GratisQualityCap.mbps) ?? "an unknown rate")"
        )
    }

    func seekBegan() {
        counter.seekBegan(at: now)
        avStalled = false
    }

    /// Every playback state either player publishes.
    func observe(_ state: PlaybackState, in session: MediaSession) {
        self.session = session
        lastState = state
        evaluate()
    }

    // MARK: - From the players

    /// MPV's cache report (`demuxer-cache-state`): the input rate in bytes per second, the end of the cached media on
    /// the title's clock, and the bytes in the cache.
    func observeMPV(inputRate bytesPerSecond: Int64, bufferedEnd: Double?, totalBytes: Int64?) {
        if bytesPerSecond > 0 {
            let at = now
            mpvRates.append((at, Int(bytesPerSecond) * 8))
            mpvRates.removeAll { at - $0.at > 20 }
        }

        lastCache = (bufferedEnd, totalBytes)

        #if DEBUG
        if reloadCheck != nil {
            logger.debug(
                "Smart Maximum: cache report \(bufferedEnd.map { String(format: "%.2f", $0) } ?? "none") s, \(totalBytes ?? 0) bytes, input \(bytesPerSecond * 8) bps"
            )
        }
        #endif

        runReloadCheck()
    }

    /// AVPlayer's item for this load.
    func observeAV(_ item: AVPlayerItem) {
        detachAV()
        avItem = item

        if reloadCheckPending != nil {
            reloadCheckPending = nil
            logger.notice("Smart Maximum: the new stream is not timed (AVPlayer)")
        }

        NotificationCenter.default
            .publisher(for: AVPlayerItem.playbackStalledNotification, object: item)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.avItem === item else { return }

                    self.avStalled = true
                    self.evaluate()
                }
            }
            .store(in: &avObservations)

        item.publisher(for: \.isPlaybackLikelyToKeepUp, options: [.new])
            .sink { [weak self] likely in
                Task { @MainActor [weak self] in
                    guard let self, self.avItem === item else { return }

                    self.avLikelyToKeepUp = likely
                    if likely {
                        self.avStalled = false
                    }
                    self.evaluate()
                }
            }
            .store(in: &avObservations)
    }

    private func detachAV() {
        avObservations.removeAll()
        avItem = nil
    }

    // MARK: - Counting

    private var wantsToPlay: Bool {
        session?.playbackRequestStatus == .playing
    }

    private var engine: String {
        avItem != nil ? "AVPlayer" : "MPV"
    }

    private func evaluate() {
        guard let session else { return }

        let avWaiting = avItem != nil && !lastState.isPlaying && (avStalled || !avLikelyToKeepUp)
        let buffering = wantsToPlay && !lastState.isSeeking && (lastState.isBuffering || avWaiting)
        let position = session.seconds.seconds

        let result = counter.update(playing: lastState.isPlaying, buffering: buffering, at: now, position: position)

        if let loadBeganAt, counter.hasStarted {
            // The start time of every load, so a test can compare streams.
            self.loadBeganAt = nil
            logger.info(
                "Smart Maximum: first frame \(String(format: "%.1f", now - loadBeganAt)) s after the load began (\(engine), \(GratisNetworkLink.name))"
            )
        }

        if let adjusting, adjusting.newLoad, counter.hasStarted {
            endAdjusting(
                """
                Smart Maximum: new stream playing \(String(format: "%.1f", now - adjusting.steppedAt)) s after the step down, \
                \(String(format: "%.1f", now - adjusting.stallBegan)) s after the stall began (\(engine))
                """
            )
        }

        if let finished = result.finished {
            if finished.countedSeconds >= GratisSmartMaximumRules.shortRebuffer {
                // A live ceiling waits another hour before a speed test can lift it.
                GratisBitrateCeiling.noteStall()
            }

            let line =
                "Smart Maximum: rebuffer \(String(format: "%.1f", finished.seconds)) s at \(Int(finished.position)) s (\(engine), \(GratisNetworkLink.name))"
            if finished.countedSeconds >= finished.seconds - 0.05 {
                logger.notice("\(line)")
            } else if finished.counted {
                logger
                    .notice(
                        "\(line), \(String(format: "%.1f", finished.countedSeconds)) s of it counted (the rest within 4 s of a load, a seek or a first frame)"
                    )
            } else {
                logger.debug("\(line), not counted (within 4 s of a load, a seek or a first frame)")
            }
        }

        if counter.current != nil {
            startTick()
        } else {
            tick?.cancel()
            tick = nil
        }

        if case let .stepDown(reason) = result.decision {
            let stallBegan = result.finished?.start ?? counter.current?.start ?? now
            stepDown(reason: reason, at: position, stallBegan: stallBegan, in: session)
        }

        runReloadCheck()
    }

    private func endAdjusting(_ line: String) {
        noteLimit?.cancel()
        noteLimit = nil
        adjusting = nil
        isAdjusting = false
        logger.notice("\(line)")
    }

    private func startAdjusting(stallBegan: TimeInterval) {
        adjusting = (stallBegan, now, false)
        isAdjusting = true

        noteLimit?.cancel()
        noteLimit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(GratisSmartMaximumRules.noteLimit))
            guard !Task.isCancelled, let self, self.isAdjusting else { return }

            self.endAdjusting("Smart Maximum: note taken down after 20 s; the new stream was not playing yet")
        }
    }

    private func startTick() {
        guard tick == nil else { return }

        tick = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }

                self.tick = nil
                self.evaluate()
                return
            }
        }
    }

    // MARK: - Stepping down

    /// MPV's cache speed over the last 10 s, or AVPlayer's observed bitrate.
    private func throughput() -> Int? {
        if let avItem {
            let observed = avItem.accessLog()?.events.last?.observedBitrate ?? 0
            return observed.isFinite && observed > 0 ? Int(observed) : nil
        }

        let recent = mpvRates.filter { now - $0.at <= 10 }.map(\.bitsPerSecond)
        guard recent.isNotEmpty else { return nil }

        return recent.reduce(0, +) / recent.count
    }

    private func stepDown(reason: String, at position: Double, stallBegan: TimeInterval, in session: MediaSession) {
        let requested = session.playbackBitrate

        guard requested == .max || requested == .auto else {
            logger.notice("Smart Maximum: \(reason), but \(requested.displayTitle) was picked, so no step down")
            return
        }

        let capSent = GratisQualityCap.lastSent
        let source = session.playbackItem?.mediaSource.bitrate
        let measured = throughput()
        let ceiling = GratisSmartMaximumRules.ceiling(capSent: capSent, sourceBitrate: source, throughput: measured)

        if let capSent, ceiling >= capSent {
            logger.notice("Smart Maximum: \(reason) at \(Int(position)) s, already at \(GratisQualityCap.mbps(capSent)); no lower step")
            return
        }

        let playing = GratisSmartMaximumRules.playing(capSent: capSent, sourceBitrate: source)
        GratisBitrateCeiling.set(ceiling, playing: playing)

        logger.notice(
            """
            Smart Maximum: step down at \(Int(position)) s after \(reason) (\(engine)), \
            \(String(format: "%.1f", now - stallBegan)) s after the stall began. \
            Cap sent \(GratisQualityCap.mbps(capSent)), source \(GratisQualityCap.mbps(source)), \
            throughput \(GratisQualityCap.mbps(measured)), half floor \(GratisQualityCap.mbps(playing.map { $0 / 2 })). \
            New ceiling \(GratisQualityCap.mbps(ceiling)) for every title for \(Int(GratisBitrateCeiling.lifetime / 60)) min. \
            Link \(GratisNetworkLink.name).
            """
        )

        stepDowns += 1
        startAdjusting(stallBegan: stallBegan)
        // The new stream's first segments are timed: one extra step for this stall if they come too slowly.
        reloadCheckDue = stallBegan
        session.gratisStepDown()
    }

    // MARK: - The reload check

    private func runReloadCheck() {
        guard let running = reloadCheck, let session else { return }

        var check = running.check
        let verdict = check.observe(at: now, bufferedEnd: lastCache.end, totalBytes: lastCache.bytes)
        reloadCheck = (check, running.stallBegan)

        if check.restarts != running.check.restarts || check.flowing != running.check.flowing {
            logger.info(
                "Smart Maximum: reload check: cache end \(lastCache.end.map { String(format: "%.2f", $0) } ?? "none") s, \(lastCache.bytes ?? 0) bytes, \(check.received) bytes added, restarts \(check.restarts), bytes growing \(check.flowing)"
            )
        }

        switch verdict {
        case .waiting:
            startReloadTick()

        case let .holds(seconds, film, bitsPerSecond):
            reloadCheck = nil
            let spans = zip(seconds, film).map { String(format: "%.2f s for %.2f s of film", $0, $1) }
            logger.notice(
                """
                Smart Maximum: the new stream holds: \(spans.isEmpty ? "its first segments were in before the cache's first report" : spans.joined(separator: ", then ")), \
                cache filled at \(GratisQualityCap.mbps(bitsPerSecond)); no extra step
                """
            )

        case let .tooSlow(segment, seconds, film, bitsPerSecond, ceiling):
            reloadCheck = nil
            extraStep(
                detail: """
                up to the end of segment \(segment) of the new stream, \(String(format: "%.2f", film)) s of film took \
                \(String(format: "%.2f", seconds)) s or more to arrive, over 90 percent of its play time
                """,
                arrival: bitsPerSecond,
                ceiling: ceiling,
                stallBegan: running.stallBegan,
                in: session
            )
        }
    }

    /// Looks again as time passes, so a segment that stops arriving is caught without a new cache report.
    private func startReloadTick() {
        guard reloadTick == nil else { return }

        reloadTick = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self else { return }

            self.reloadTick = nil
            self.runReloadCheck()
        }
    }

    private func extraStep(detail: String, arrival: Int, ceiling: Int, stallBegan: TimeInterval, in session: MediaSession) {
        let requested = session.playbackBitrate
        let position = session.seconds.seconds

        guard requested == .max || requested == .auto else {
            logger.notice("Smart Maximum: \(detail), but \(requested.displayTitle) was picked, so no extra step")
            return
        }

        let capSent = GratisQualityCap.lastSent

        if let capSent, ceiling >= capSent {
            logger.notice(
                "Smart Maximum: \(detail), arrived at \(GratisQualityCap.mbps(arrival)), but 75 percent of that is not under \(GratisQualityCap.mbps(capSent)); no extra step"
            )
            return
        }

        let playing = GratisSmartMaximumRules.playing(capSent: capSent, sourceBitrate: session.playbackItem?.mediaSource.bitrate)
        GratisBitrateCeiling.set(ceiling, playing: playing)

        logger.notice(
            """
            Smart Maximum: extra step down at \(Int(position)) s during the reload (\(engine)), \
            \(String(format: "%.1f", now - stallBegan)) s after the stall began: \(detail). \
            Arrived at \(GratisQualityCap.mbps(arrival)). Cap sent \(GratisQualityCap.mbps(capSent)). \
            New ceiling \(GratisQualityCap.mbps(ceiling)) (75 percent of the arrival rate, floor 1.5 Mbps) \
            for every title for \(Int(GratisBitrateCeiling.lifetime / 60)) min. Link \(GratisNetworkLink.name).
            """
        )

        counter.stepTaken(at: now)
        stepDowns += 1
        startAdjusting(stallBegan: stallBegan)
        session.gratisStepDown()
    }
}
