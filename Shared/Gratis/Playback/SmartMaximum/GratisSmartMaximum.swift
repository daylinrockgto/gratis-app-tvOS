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
/// a note from the step down until the new stream plays without waiting and has passed its check, 20 s at most from the
/// last step.
///
/// After a step down that a stall caused, the new stream is held (MPV only): the app downloads its first segment and
/// MPV opens nothing until that is in, so no frame shows before the check (`GratisHeldSegment`, `GratisFirstSegment`).
/// The second segment is timed from MPV's cache (`GratisReloadCheck`). One that is not in once 90 percent of its play
/// time has passed takes the next step at that moment, once per stall. The stream after the extra step is held too, and
/// is the one that plays.
///
/// A hold has a limit (`GratisHoldLimit`). A stream whose first segment is not in 15 s after its hold began is released:
/// MPV is given the stream as it is given any other, the note comes down, and the player's own loading state and its own
/// error take over. No step is taken for a released stream.
@MainActor
@Observable
final class GratisSmartMaximum {

    /// Goes up by one at each step down.
    private(set) var stepDowns = 0
    /// True from a step down until the final stream plays, 20 s at most from the last step, or until a hold is released.
    private(set) var isAdjusting = false
    /// The step the note is up for. The player shows its note while it is not nil, and again when it changes.
    var adjustingStep: Int? {
        isAdjusting ? stepDowns : nil
    }

    /// The step down being waited on: when its stall began and when it stepped down, for the log.
    @ObservationIgnored
    private var adjusting: (stallBegan: TimeInterval, steppedAt: TimeInterval, newLoad: Bool, hasPlayed: Bool)?
    @ObservationIgnored
    private var noteLimit: Task<Void, Never>?
    /// Looks whether the final stream is playing, from its first frame until the note comes down.
    @ObservationIgnored
    private var noteTick: Task<Void, Never>?
    @ObservationIgnored
    private var steadyLooks = 0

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
    /// A held stream has begun, and MPV does not stop for its cache until it has enough film in hand.
    @ObservationIgnored
    private var heldStart: GratisHeldStart?
    @ObservationIgnored
    private var heldStartTick: Task<Void, Never>?
    #if DEBUG
    @ObservationIgnored
    private var loggedCache = ""
    #endif
    /// A step down is about to load its new stream, which is held.
    @ObservationIgnored
    private var isHoldDue = false
    /// The limit on the hold of the load in hand, from the hold's start until the next hold. See `GratisHoldLimit`.
    @ObservationIgnored
    private var holdLimit: GratisHoldLimit?
    /// Looks at the limit when it is due.
    @ObservationIgnored
    private var holdLimitTimer: Task<Void, Never>?
    /// When this stall's first hold began, for the hold of the stream after its extra step.
    @ObservationIgnored
    private var stallHoldBegan: TimeInterval?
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
        endHeldStart()
        // The last load's hold is over, whatever came of it.
        endHoldLimit()

        // Only MPV's load is held (the resolver prepares a held start for MPV alone), so only MPV's gets the limit.
        if isHoldDue, session.player is MPVMediaPlayer {
            let began = beginHoldLimit(isFirstOfStall: reloadCheckPending != nil)
            GratisTranscodeStart.hold = hold(stallBegan: reloadCheckPending, began: began)
        } else {
            GratisTranscodeStart.hold = nil
        }

        isHoldDue = false
    }

    /// Holds the load that just began until its first segment is in. With `stallBegan`, a segment that is too slow takes
    /// the extra step. Without, the extra step has been taken for this stall and this stream is the one that plays.
    /// `began` is when the hold began, which names it.
    private func hold(stallBegan: TimeInterval?, began: TimeInterval) -> GratisHeldSegment.Hold {
        GratisHeldSegment.Hold { [weak self] film, verdict in
            guard let self, let session, case let .tooSlow(seconds, bitsPerSecond, ceiling) = verdict else { return false }

            // A hold that was released at its limit, or that another load ended, takes no step.
            guard holdLimit?.streamHoldBegan == began, holdLimit?.verdict == .held else { return false }

            let detail = """
            segment 1 of the new stream was not in \(String(format: "%.2f", seconds)) s after its first byte, \
            90 percent of its \(String(format: "%.2f", film)) s of film
            """

            guard let stallBegan else {
                logger.notice(
                    "Smart Maximum: \(detail), at \(GratisQualityCap.mbps(bitsPerSecond)); the extra step has been taken, so it plays"
                )
                return false
            }

            // Whatever comes of it, this stall's extra step has been decided.
            reloadCheckPending = nil

            return extraStep(detail: detail, arrival: bitsPerSecond, ceiling: ceiling, stallBegan: stallBegan, in: session)
        }
    }

    /// What MPV opened for the load that just began: where its list starts on the title's clock, its first segments'
    /// play time, from `GratisTranscodeStart`'s copy, and the first segment when it was held. Starts the reload check
    /// when a step down waits on one.
    func streamList(start: Duration?, segments: [Double], held: GratisHeldSegment.Arrived?) {
        var firstRate: Int?

        // MPV has the stream: nothing is held any more.
        endHoldLimit()

        if start != nil, let held {
            beginHeldStart(held: held)
        }

        if case let .holds(seconds, bitsPerSecond) = held?.verdict {
            firstRate = bitsPerSecond
            logger.notice(
                "Smart Maximum: segment 1 was in before MPV opened the stream: \(String(format: "%.2f", seconds)) s for \(String(format: "%.2f", held?.film ?? 0)) s of film, at \(GratisQualityCap.mbps(bitsPerSecond))"
            )
        }

        guard let stallBegan = reloadCheckPending else { return }

        reloadCheckPending = nil

        let playing = GratisSmartMaximumRules.playing(
            capSent: GratisQualityCap.lastSent,
            sourceBitrate: session?.playbackItem?.mediaSource.bitrate
        )

        guard let start,
              let check = GratisReloadCheck(
                  listStart: start / .seconds(1),
                  segments: segments,
                  bitsPerSecond: playing,
                  firstRate: firstRate
              )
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

    /// The first segment is in and MPV is about to open the stream. It plays at once, or after a short wait when the next
    /// segments would come too late for it, and does not stop for its cache until it has enough film in hand.
    private func beginHeldStart(held: GratisHeldSegment.Arrived) {
        guard let player = session?.player as? MPVMediaPlayer else { return }

        let delay = GratisFirstSegment.startDelay(seconds: held.seconds, film: held.film)
        heldStart = GratisHeldStart(film: held.film, playsAt: now + delay)
        // The last stream's cache says nothing about this one.
        lastCache = (nil, nil)

        if delay == 0 {
            player.gratisStopsForCache(false)
        }

        logger.info("Smart Maximum: the new stream plays \(String(format: "%.2f", delay)) s after MPV opens it")

        heldStartTick = Task { [weak self, weak player] in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, self?.heldStart != nil else { return }

                player?.gratisStopsForCache(false)
            }

            while !Task.isCancelled {
                self?.lookAtHeldStart()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func lookAtHeldStart() {
        // Until the first frame, the position is still the one asked for.
        guard let heldStart, let session, lastState.isReady, loadBeganAt == nil else { return }

        let position = session.seconds.seconds

        guard let end = heldStart.look(at: now, position: position, bufferedEnd: lastCache.end) else { return }

        endHeldStart()

        let reason = switch end {
        case .ready: "enough film is in hand"
        case .ranOut: "the film ran out"
        case .limit: "30 s have passed"
        }
        logger.info(
            "Smart Maximum: MPV stops for its cache again, \(reason): \(String(format: "%.2f", (lastCache.end ?? position) - position)) s ahead at \(String(format: "%.2f", position)) s"
        )
    }

    private func endHeldStart() {
        guard heldStart != nil else { return }

        heldStart = nil
        heldStartTick?.cancel()
        heldStartTick = nil
        (session?.player as? MPVMediaPlayer)?.gratisStopsForCache(true)
    }

    // MARK: - The hold's limit

    /// A stream's hold begins now. Returns when, which names the hold.
    private func beginHoldLimit(isFirstOfStall: Bool) -> TimeInterval {
        let began = now

        if isFirstOfStall || stallHoldBegan == nil {
            stallHoldBegan = began
        }

        holdLimit = GratisHoldLimit(beganAt: began, stallHoldBegan: stallHoldBegan)
        armHoldLimit()

        return began
    }

    /// Looks at the limit when it is due.
    private func armHoldLimit() {
        holdLimitTimer?.cancel()
        holdLimitTimer = nil

        guard let holdLimit, holdLimit.verdict == .held else { return }

        let wait = holdLimit.remaining(at: now)

        holdLimitTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }

            self.lookAtHoldLimit()
        }
    }

    private func lookAtHoldLimit() {
        guard var limit = holdLimit else { return }

        // The segment is in and MPV is about to open the stream: nothing is held any more.
        guard GratisTranscodeStart.isHolding else {
            endHoldLimit()
            return
        }

        let verdict = limit.look(at: now)
        holdLimit = limit

        switch verdict {
        case .held:
            // The timer woke a moment early.
            armHoldLimit()

        case let .released(seconds):
            holdLimitTimer = nil
            releaseHold(after: seconds)

        case .ended:
            break
        }
    }

    /// The held stream's first segment is not in at the hold's limit. MPV is given the stream as it is given any other,
    /// so the player's own loading state shows, and its own error if the stream never comes. The note comes down. No
    /// step is taken, and the stream is not timed: from here it is a stream like any other.
    private func releaseHold(after seconds: TimeInterval) {
        guard let released = GratisTranscodeStart.releaseHold() else { return }

        // The stall's extra step, if it was still to come, is not taken.
        reloadCheckPending = nil

        let next = switch released {
        case .address: "the server has not given the stream's address yet, and the load goes on without a hold"
        case .stream: "MPV opens the stream itself"
        }
        logger.notice(
            "Smart Maximum: hold released after \(String(format: "%.1f", seconds)) s, the new stream's first segment was not in: \(next). No step down (\(engine), \(GratisNetworkLink.name))"
        )

        if holdLimit?.takesNoteDown == true, let adjusting {
            endAdjusting(
                """
                Smart Maximum: note taken down at the release of the hold: \
                \(String(format: "%.1f", now - adjusting.steppedAt)) s after the last step down, \
                \(String(format: "%.1f", now - adjusting.stallBegan)) s after the stall began; the new stream was not playing yet
                """
            )
        }
    }

    /// The hold is over before its limit: MPV has the stream, or another load took its place.
    private func endHoldLimit() {
        holdLimitTimer?.cancel()
        holdLimitTimer = nil
        holdLimit?.end()
    }

    /// The session stopped or failed: the player closes, or its error shows. Nothing is held from here, no note is up
    /// and no timer is left running.
    func playbackEnded() {
        endHoldLimit()
        endHeldStart()

        if isAdjusting {
            endAdjusting("Smart Maximum: note taken down, playback ended")
        }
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

        lookAtHeldStart()

        #if DEBUG
        let report = "\(bufferedEnd.map { String(format: "%.2f", $0) } ?? "none") s, \(totalBytes ?? 0) bytes"

        // For the length of the note, once for each change.
        if adjusting != nil, report != loggedCache {
            loggedCache = report
            logger.debug("Smart Maximum: cache report \(report), input \(bytesPerSecond * 8) bps")
        }
        #endif

        runReloadCheck()
    }

    /// AVPlayer's item for this load.
    func observeAV(_ item: AVPlayerItem) {
        detachAV()
        avItem = item
        // AVPlayer has the stream, and its streams are never held.
        endHoldLimit()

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

        if let adjusting, adjusting.newLoad, !adjusting.hasPlayed, counter.hasStarted {
            self.adjusting?.hasPlayed = true
            logger.notice(
                """
                Smart Maximum: new stream playing \(String(format: "%.1f", now - adjusting.steppedAt)) s after the step down, \
                \(String(format: "%.1f", now - adjusting.stallBegan)) s after the stall began (\(engine))
                """
            )
            startNoteTick()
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
        noteTick?.cancel()
        noteTick = nil
        adjusting = nil
        isAdjusting = false
        logger.notice("\(line)")
    }

    /// The new stream has shown a frame. The note comes down once it plays without waiting, twice in a row a quarter of
    /// a second apart, and its check is over: until then the extra step can still replace it.
    private func startNoteTick() {
        noteTick?.cancel()
        steadyLooks = 0
        noteTick = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self, let adjusting else { return }

                let isSteady = lastState.isPlaying && !lastState.isBuffering && !lastState.isWaitingForDisplay
                    && counter.current == nil && reloadCheck == nil && reloadCheckPending == nil
                steadyLooks = isSteady ? steadyLooks + 1 : 0

                if steadyLooks >= 2 {
                    endAdjusting(
                        """
                        Smart Maximum: note taken down, the final stream plays: \
                        \(String(format: "%.1f", now - adjusting.steppedAt)) s after the last step down, \
                        \(String(format: "%.1f", now - adjusting.stallBegan)) s after the stall began (\(engine))
                        """
                    )
                    return
                }
            }
        }
    }

    private func startAdjusting(stallBegan: TimeInterval) {
        adjusting = (stallBegan, now, false, false)
        isAdjusting = true

        noteTick?.cancel()
        noteTick = nil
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
        isHoldDue = true
        session.gratisStepDown()
    }

    // MARK: - The reload check

    private func runReloadCheck() {
        // Once MPV says the new stream is open, its cache reports can only be that stream's.
        guard let running = reloadCheck, let session, lastState.isReady else { return }

        var check = running.check
        let verdict = check.observe(at: now, bufferedEnd: lastCache.end, totalBytes: lastCache.bytes, isOpen: true)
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

    /// True when the extra step was taken and its stream is loading.
    @discardableResult
    private func extraStep(
        detail: String,
        arrival: Int,
        ceiling: Int,
        stallBegan: TimeInterval,
        in session: MediaSession
    ) -> Bool {
        let requested = session.playbackBitrate
        // A held stream has no item yet, and its position is where it will start.
        let position = session.playbackItem == nil
            ? (session.intent.configuration.startSeconds ?? .zero).seconds
            : session.seconds.seconds

        guard requested == .max || requested == .auto else {
            logger.notice("Smart Maximum: \(detail), but \(requested.displayTitle) was picked, so no extra step")
            return false
        }

        let capSent = GratisQualityCap.lastSent

        if let capSent, ceiling >= capSent {
            logger.notice(
                "Smart Maximum: \(detail), arrived at \(GratisQualityCap.mbps(arrival)), but 75 percent of that is not under \(GratisQualityCap.mbps(capSent)); no extra step"
            )
            return false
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
        isHoldDue = true

        return session.gratisStepDown()
    }
}
