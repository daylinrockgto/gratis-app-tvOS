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

    /// MPV's cache input rate (`demuxer-cache-state` raw-input-rate), bytes per second.
    func observeMPV(inputRate bytesPerSecond: Int64) {
        guard bytesPerSecond > 0 else { return }

        let at = now
        mpvRates.append((at, Int(bytesPerSecond) * 8))
        mpvRates.removeAll { at - $0.at > 20 }
    }

    /// AVPlayer's item for this load.
    func observeAV(_ item: AVPlayerItem) {
        detachAV()
        avItem = item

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
        session.gratisStepDown()
    }
}
