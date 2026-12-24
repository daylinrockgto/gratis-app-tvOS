//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

// Smart Maximum. Playback must never keep stopping and starting on a connection that cannot carry the file, and
// nobody should have to open Settings to stop it. Maximum stays the default and keeps its meaning: the file as it is
// whenever the connection carries it. Quality drops only when the stream is actually stalling.
//
// This file holds the rules and nothing else. It uses Foundation only, so the rules can be compiled and tested on
// the Mac by themselves (Tools/Gratis/SmartMaximumRulesTest).

enum GratisSmartMaximumRules {

    /// One rebuffer this long steps the quality down.
    static let longRebuffer: TimeInterval = 2.5
    /// Two rebuffers at least this long, within `shortRebufferWindow`, step the quality down.
    static let shortRebuffer: TimeInterval = 0.7
    static let shortRebufferWindow: TimeInterval = 120
    /// At most one step down in this time.
    static let stepDownSpacing: TimeInterval = 30
    /// Waiting within this long of a seek, of a load (a quality change included) or of a new stream's first frame is
    /// not counted. A wait that goes on past it is counted from the end of it.
    static let grace: TimeInterval = 4

    /// The new ceiling is the lower of these shares of what was playing and of the measured throughput.
    static let playingShare = 0.6
    static let throughputShare = 0.75
    /// One step down never sets the ceiling below this share of what was playing. A link that is still too slow
    /// stalls again, and the next step down can come 30 s later.
    static let halfFloorShare = 0.5
    /// A step down never goes below this.
    static let floor = 1_500_000
    /// A ceiling applies to every title on this device for this long.
    static let ceilingLifetime: TimeInterval = 12 * 3600

    /// A live ceiling can be lifted by a background speed test once this long has passed since the last stall.
    static let recoveryWait: TimeInterval = 3600
    /// The share of a speed test's measured speed the link is taken to carry, the same share Auto uses.
    static let recoveryShare = 0.7
    /// A speed test lifts a ceiling only when that share of it is above the ceiling times this: the ceiling's next
    /// step up.
    static let recoveryMargin = 1.25

    /// The note "Adjusting picture quality to keep playback smooth" stays up until the new stream plays, and no
    /// longer than this.
    static let noteLimit: TimeInterval = 20

    /// A held stream whose first segment is not in this long after its hold began is released to the player, and the
    /// note comes down. See `GratisHoldLimit`.
    static let holdLimit: TimeInterval = 15

    /// The ceiling after a step down: the lower of 60 percent of what was playing and 75 percent of the measured
    /// throughput, never below 1.5 Mbps, then raised to half of what was playing if it came out lower. What was
    /// playing is the cap sent to the server, or the source's own bitrate when that is lower. Either input may be
    /// missing; with neither, the floor.
    static func ceiling(capSent: Int?, sourceBitrate: Int?, throughput: Int?) -> Int {
        let playing = playing(capSent: capSent, sourceBitrate: sourceBitrate)
        var candidates: [Double] = []

        if let playing {
            candidates.append(Double(playing) * playingShare)
        }

        if let throughput, throughput > 0 {
            candidates.append(Double(throughput) * throughputShare)
        }

        guard let lowest = candidates.min(), lowest.isFinite else { return floor }

        let ceiling = max(floor, Int(lowest))

        guard let playing else { return ceiling }

        return max(ceiling, Int(Double(playing) * halfFloorShare))
    }

    /// What was playing: the cap sent, or the source's own bitrate when that is lower.
    static func playing(capSent: Int?, sourceBitrate: Int?) -> Int? {
        [capSent, sourceBitrate].compactMap(\.self).filter { $0 > 0 }.min()
    }
}

/// Counts rebuffers and decides when to step down. All times are seconds on one monotonic clock, passed in, so the
/// counter can be driven by a test.
struct GratisRebufferCounter {

    enum Decision: Equatable {

        case none
        case stepDown(reason: String)
    }

    struct Rebuffer: Equatable {

        let start: TimeInterval
        let position: Double
    }

    /// A rebuffer that has ended, with how long it lasted and how much of that came after the grace.
    struct Finished: Equatable {

        let start: TimeInterval
        let seconds: TimeInterval
        let countedSeconds: TimeInterval
        let position: Double

        var counted: Bool {
            countedSeconds > 0
        }
    }

    /// Playback has started since the last load: the first load's buffering is not a rebuffer.
    private(set) var hasStarted = false
    private(set) var current: Rebuffer?
    private(set) var lastStepDown: TimeInterval?

    private var graceUntil: TimeInterval = 0
    private var currentStepped = false
    /// End times of finished rebuffers of `shortRebuffer` or more that have not yet led to a step down.
    private var shortOnes: [TimeInterval] = []

    /// A new stream is loading: the first item, a step down, a quality or version pick, a retry.
    mutating func loadBegan(at now: TimeInterval) {
        hasStarted = false
        graceUntil = now + GratisSmartMaximumRules.grace
        current = nil
        currentStepped = false
        shortOnes = []
    }

    /// A seek was asked for. A rebuffer under way is dropped: the wait that follows belongs to the seek.
    mutating func seekBegan(at now: TimeInterval) {
        graceUntil = now + GratisSmartMaximumRules.grace
        current = nil
        currentStepped = false
    }

    /// Call on every playback update.
    /// - Parameters:
    ///   - playing: the player is playing (frames are moving).
    ///   - buffering: the player is waiting for data while it wants to play.
    ///   - position: the playback position, for the log.
    mutating func update(
        playing: Bool,
        buffering: Bool,
        at now: TimeInterval,
        position: Double
    ) -> (finished: Finished?, decision: Decision) {
        if playing, !hasStarted {
            // A new stream's first frame. A fresh transcode often waits once more just after it, while the server is
            // still ahead by only a segment or two: that is the start, not a stall.
            hasStarted = true
            graceUntil = max(graceUntil, now + GratisSmartMaximumRules.grace)
        }

        var finished: Finished?
        var decision = Decision.none

        if buffering {
            if current == nil, hasStarted {
                current = Rebuffer(start: now, position: position)
                currentStepped = false
            }

            if let current,
               !currentStepped,
               counted(current, at: now) >= GratisSmartMaximumRules.longRebuffer,
               canStepDown(at: now) {
                currentStepped = true
                decision = stepDown(at: now, reason: "a rebuffer of 2.5 s or more")
            }
        } else if let current {
            let seconds = now - current.start
            let countedSeconds = counted(current, at: now)
            finished = Finished(start: current.start, seconds: seconds, countedSeconds: countedSeconds, position: current.position)

            if countedSeconds > 0, !currentStepped {
                if countedSeconds >= GratisSmartMaximumRules.longRebuffer, canStepDown(at: now) {
                    decision = stepDown(at: now, reason: "a rebuffer of 2.5 s or more")
                } else if countedSeconds >= GratisSmartMaximumRules.shortRebuffer {
                    shortOnes.append(now)
                    shortOnes.removeAll { now - $0 > GratisSmartMaximumRules.shortRebufferWindow }

                    if shortOnes.count >= 2, canStepDown(at: now) {
                        decision = stepDown(at: now, reason: "two rebuffers of 0.7 s or more within 2 minutes")
                    }
                }
            }

            self.current = nil
            currentStepped = false
        }

        return (finished, decision)
    }

    /// The part of a rebuffer that came after the grace.
    private func counted(_ rebuffer: Rebuffer, at now: TimeInterval) -> TimeInterval {
        max(0, now - max(rebuffer.start, graceUntil))
    }

    private func canStepDown(at now: TimeInterval) -> Bool {
        guard let lastStepDown else { return true }

        return now - lastStepDown >= GratisSmartMaximumRules.stepDownSpacing
    }

    /// A step down taken outside the counter (the reload check's extra step): the next one waits 30 s from it.
    mutating func stepTaken(at now: TimeInterval) {
        lastStepDown = now
        shortOnes = []
    }

    private mutating func stepDown(at now: TimeInterval, reason: String) -> Decision {
        lastStepDown = now
        shortOnes = []

        return .stepDown(reason: reason)
    }
}

/// The first segment of the new stream after a stall's step down, timed while the player waits (Daylin's decision of
/// 2026-12-22). The app downloads that segment itself and the player opens nothing until it is in, so no frame of a
/// stream the link cannot carry is ever shown.
///
/// Timed from the segment's first byte, so the time the server takes to start its transcode does not count. If it is not
/// in once 90 percent of its play time has passed, it is too slow at that moment, without waiting for the rest: the
/// next step is 75 percent of the rate it was arriving at, never below 1.5 Mbps.
///
/// The player reports its cache only a whole segment at a time, so from its reports a slow first segment could be
/// judged only once it was in: 5.2 s for 3 s of film on the Apple TV on 2026-12-22, where this decides at 2.7 s.
struct GratisFirstSegment: Equatable {

    enum Verdict: Equatable {

        case waiting
        /// It arrived in time: how long it took from its first byte, and the rate it came at.
        case holds(seconds: Double, bitsPerSecond: Int)
        /// 90 percent of its play time passed without it, or it took longer than that.
        case tooSlow(seconds: Double, bitsPerSecond: Int, ceiling: Int)
    }

    /// The segment's play time.
    let film: Double

    private(set) var firstByteAt: TimeInterval?
    private(set) var bytes: Int64 = 0
    private(set) var verdict = Verdict.waiting
    /// The bytes that came with the first byte. They took no time that was measured, so the rate leaves them out.
    private var firstBytes: Int64 = 0

    init?(film: Double) {
        guard film.isFinite, film > 0 else { return nil }

        self.film = film
    }

    /// When the segment is too slow if it is not in by then. Nil until its first byte.
    var deadline: TimeInterval? {
        firstByteAt.map { $0 + GratisReloadCheck.arrivalShare * film }
    }

    /// How long to wait, from the moment MPV opens the stream, before it plays: 0 when the next segments come fast
    /// enough. They are taken to be as long and to come as fast as the first, which took `seconds`. The second and the
    /// third have to be in 0.6 s before they are due (`GratisHeldStart` keeps MPV from stopping for them any earlier).
    /// Never longer than one segment.
    static func startDelay(seconds: Double, film: Double) -> Double {
        guard seconds.isFinite, film.isFinite, film > 0 else { return 0 }

        let late = seconds - film

        return min(max(0, max(late, 2 * late) + 0.6), film)
    }

    /// `count` more bytes arrived.
    mutating func received(_ count: Int64, at now: TimeInterval) -> Verdict {
        guard count > 0 else { return look(at: now) }

        bytes += count

        guard firstByteAt != nil else {
            firstByteAt = now
            firstBytes = count
            return verdict
        }

        return look(at: now)
    }

    /// The whole segment is in.
    mutating func finished(at now: TimeInterval) -> Verdict {
        guard verdict == .waiting, let firstByteAt, let deadline else { return verdict }

        let seconds = now - firstByteAt
        verdict = now > deadline ? tooSlow(at: now) : .holds(seconds: seconds, bitsPerSecond: rate(at: now))

        return verdict
    }

    /// One look as time passes. A decided segment keeps its verdict.
    mutating func look(at now: TimeInterval) -> Verdict {
        guard verdict == .waiting, let deadline, now >= deadline else { return verdict }

        verdict = tooSlow(at: now)

        return verdict
    }

    private func tooSlow(at now: TimeInterval) -> Verdict {
        let rate = rate(at: now)

        return .tooSlow(
            seconds: now - (firstByteAt ?? now),
            bitsPerSecond: rate,
            ceiling: max(GratisSmartMaximumRules.floor, Int(Double(rate) * GratisReloadCheck.rateShare))
        )
    }

    private func rate(at now: TimeInterval) -> Int {
        guard let firstByteAt else { return 0 }

        // A segment that came in one piece has no later bytes to time, so all of it counts.
        let counted = bytes > firstBytes ? bytes - firstBytes : (verdict == .waiting && now >= (deadline ?? .infinity) ? 0 : bytes)
        let rate = Double(counted) * 8 / max(now - firstByteAt, 0.001)

        return rate.isFinite ? Int(min(rate, Double(Int32.max))) : 0
    }
}

/// The limit on a hold (decided 2026-12-24). While a stream is held the player has nothing to load and the note is up.
/// Without a limit a first segment that came a little at a time held the stream for as long as it came, and one that
/// stopped ended the hold only at the app's own request timeouts, 30 s without data each. So a stream whose first
/// segment is not in 15 s after its hold began is released: the player is given the stream as it is given any other,
/// the note comes down, and the player's own loading state and its own error take over, as for any stream that does
/// not arrive. A release takes no step down, and the released stream is not timed.
///
/// A hold ends before its limit when its segment is in, or when another load takes the stream's place, the extra step
/// among them. The stream after the extra step is held with a limit of its own.
struct GratisHoldLimit: Equatable {

    enum Verdict: Equatable {

        /// The stream is held and its limit has not come.
        case held
        /// The limit came with the segment not in, `seconds` after the clock's origin.
        case released(seconds: TimeInterval)
        /// The hold ended before its limit.
        case ended
    }

    /// When the stall's first hold began: at the step down the stall caused.
    let stallHoldBegan: TimeInterval
    /// When this stream's hold began: at that step down, or at the extra step for the stream that follows it.
    let streamHoldBegan: TimeInterval

    private(set) var verdict = Verdict.held

    /// A hold that begins now. `stallHoldBegan` is nil for the first hold of a stall, which begins both.
    init(beganAt now: TimeInterval, stallHoldBegan: TimeInterval? = nil) {
        streamHoldBegan = now
        self.stallHoldBegan = min(stallHoldBegan ?? now, now)
    }

    /// Where the 15 s count from. Built: this stream's own hold, so after an extra step they start again at that step,
    /// the way the note's 20 s do. The other reading, 15 s from the stall's first hold however many streams it held, is
    /// `stallHoldBegan` here, and nothing else changes.
    var clockOrigin: TimeInterval {
        streamHoldBegan
    }

    /// When the stream is released if its segment is not in by then.
    var releaseAt: TimeInterval {
        clockOrigin + GratisSmartMaximumRules.holdLimit
    }

    /// The note comes down with the release: the stream it spoke of is the player's own to load from there. A hold that
    /// ends with its segment in leaves the note up until that stream plays.
    var takesNoteDown: Bool {
        if case .released = verdict {
            return true
        }

        return false
    }

    /// How long until the limit, for the app's timer. Never under 0.
    func remaining(at now: TimeInterval) -> TimeInterval {
        max(0, releaseAt - now)
    }

    /// The hold is over before its limit: its segment is in, or another load took the stream's place.
    mutating func end() {
        guard verdict == .held else { return }

        verdict = .ended
    }

    /// One look as time passes. A hold that was released or has ended keeps its verdict.
    mutating func look(at now: TimeInterval) -> Verdict {
        guard verdict == .held, now >= releaseAt else { return verdict }

        verdict = .released(seconds: now - clockOrigin)

        return verdict
    }
}

/// The start of a held stream, while MPV does not stop for its cache.
///
/// MPV's sound output takes film ahead of the picture, 1.7 to 2 s of it on the Apple TV on 2026-12-23. MPV calls its
/// cache empty when that output has read it to the end, with 2 s of film still to play. It then stops, drops the sound
/// it had taken, which skips about 1.5 s of film, and is nearer the end of the cache than before. At 2.5 Mbps, with
/// each 3 s segment in after 2.3 to 2.6 s, that made three stops in the first 12 s of a stream the link could carry.
/// So MPV stops for its cache again only once it has enough film in hand, or when the film has really run out.
struct GratisHeldStart: Equatable {

    enum End: Equatable {

        /// Enough film is in hand.
        case ready
        /// The film ran out. MPV stops, as it does for any other stream.
        case ranOut
        /// It has gone on too long.
        case limit
    }

    /// How far ahead MPV's sound output takes film.
    static let playerLead = 2.0
    /// The longest a stream plays this way.
    static let longest: TimeInterval = 30

    /// The first segment's play time. The next ones are taken to be as long.
    let film: Double
    /// When the stream begins to play.
    let playsAt: TimeInterval

    /// Film in hand from which MPV can stop for its cache again: with one more segment's play time gone before the next
    /// one is in, there is still more than the sound output takes.
    var enough: Double {
        film + Self.playerLead + 0.5
    }

    /// One look. `position` and `bufferedEnd` are on the title's clock. Nil to go on.
    func look(at now: TimeInterval, position: Double, bufferedEnd: Double?) -> End? {
        if now - playsAt >= Self.longest {
            return .limit
        }

        guard let bufferedEnd else { return nil }

        let ahead = bufferedEnd - position

        if ahead >= enough {
            return .ready
        }

        // Before it plays, the position can be anywhere.
        return now > playsAt + 0.5 && ahead < 0.2 ? .ranOut : nil
    }
}

/// The step down checked during the reload (Daylin's decision of 2026-12-21). After a step down that a stall caused,
/// the new stream's first segments are timed as they arrive. If one takes longer to arrive than 90 percent of the time
/// it plays, the link cannot carry the new ceiling, so the next step is taken at once, without waiting for another
/// stall: 75 percent of the rate those segments arrived at, never below 1.5 Mbps. The decision comes within the first
/// two segments, and there is at most one such extra step for each stall.
///
/// Arrival is read from the player's cache: a span of film has arrived when the cached media reaches its end on the
/// title's clock, or when the bytes added to the cache since the span began reach 90 percent of what that film takes
/// at the new stream's bit rate. MPV's cache end can stay at a segment's end for seconds after the next segment's
/// bytes are in (seen on the Apple TV on 2026-12-22, with the link at full speed), so the bytes count too. MPV
/// reports its cache only once the stream is open, and opening reads part of the first segment, so each span is
/// timed from the first report or the last span's arrival, and judged against 90 percent of the film it holds. A
/// span still not in once 90 percent of that film's play time has gone is already too slow.
///
/// The first reports of a load can be the old stream's cache. The timing starts again when the cache reports nothing
/// (a new stream is opening), when its end goes back, or when its bytes fall before they have grown. Until they have
/// grown nothing is decided, unless the player says the new stream is open (`isOpen`): then the reports can only be the
/// new stream's, and a segment of which nothing has been reported by its deadline is too slow. Once playing, the cache
/// drops what is behind the play position, so its bytes can fall while data arrives: the rate counts only the bytes
/// added from one report to the next.
///
/// When the app has already timed the first segment (`GratisFirstSegment`), it is in before the player opens anything,
/// so this times the second.
struct GratisReloadCheck {

    /// A segment that takes longer than this share of its play time to arrive is too slow.
    static let arrivalShare = 0.9
    /// The extra step's ceiling is this share of the rate the segments arrived at.
    static let rateShare = 0.75
    /// The segments timed.
    static let segmentsTimed = 2
    /// The cache's end can stop just short of a segment's end (its last frame); this much short counts as arrived.
    static let endTolerance = 0.25
    /// A part of a segment shorter than this, left when timing starts, is timed together with the next segment.
    static let shortestPart = 1.0
    /// A span has arrived once this share of its film's bytes, at the new stream's bit rate, has been added.
    static let byteShare = 0.9

    enum Verdict: Equatable {

        case waiting
        /// Every timed span arrived in time: how long each took, and how much film each held, in seconds; and the rate
        /// the cache's bytes came at. Both empty when the segments were in before the cache's first report.
        case holds(seconds: [Double], film: [Double], bitsPerSecond: Int)
        /// The span ending at segment `segment` (1 or 2) took, or had already taken, `seconds` for `film` seconds of
        /// film, over 90 percent of it.
        case tooSlow(segment: Int, seconds: Double, film: Double, bitsPerSecond: Int, ceiling: Int)
    }

    /// Where the new stream starts on the title's clock: the start of its list's first segment.
    let listStart: Double
    /// The play time of the list's first segments, at most two.
    let segments: [Double]
    /// The new stream's bit rate, when known: the lower of the cap sent and the source's.
    let bitsPerSecond: Int?
    /// The rate the first segment came at, when the app timed it.
    let firstRate: Int?

    private(set) var verdict = Verdict.waiting
    /// The ends of the timed segments on the title's clock.
    private let ends: [Double]
    /// When the timing started: the first report, or the last restart.
    private var origin: TimeInterval?
    /// The bytes added to the cache since the origin, counting only the rises from one report to the next.
    private(set) var received: Int64 = 0
    /// The start of the span being timed: a time, where its film starts, and the bytes added before it.
    private var mark: (at: TimeInterval, end: Double, bytes: Int64) = (0, 0, 0)
    /// The segment whose end is waited for, from 0.
    private var next = 0
    private var last: (bytes: Int64, end: Double) = (0, 0)
    /// The cache's bytes have grown since the origin: the reports are the new stream's.
    var flowing: Bool {
        received > 0
    }

    /// How many times the timing started again: the cache reported nothing, or went back.
    private(set) var restarts = 0
    private var seconds: [Double] = []
    private var film: [Double] = []

    /// Nil without a segment to time.
    init?(listStart: Double, segments: [Double], bitsPerSecond: Int? = nil, firstRate: Int? = nil) {
        let timed = Array(segments.prefix(Self.segmentsTimed))

        guard listStart.isFinite, !timed.isEmpty, timed.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }

        self.listStart = listStart
        self.segments = timed
        self.bitsPerSecond = bitsPerSecond.flatMap { $0 > 0 ? $0 : nil }
        self.firstRate = firstRate.flatMap { $0 > 0 ? $0 : nil }

        var ends: [Double] = []
        var end = listStart
        for segment in timed {
            end += segment
            ends.append(end)
        }
        self.ends = ends
    }

    /// One look at the new stream's cache: the end of the cached media on the title's clock and the bytes in the cache.
    /// Call on every cache report, and again as time passes; a decided check keeps its verdict. `isOpen`: the player has
    /// the new stream open, so the reports are its own.
    mutating func observe(at now: TimeInterval, bufferedEnd: Double?, totalBytes: Int64?, isOpen: Bool = false) -> Verdict {
        guard verdict == .waiting else { return verdict }
        guard let totalBytes, totalBytes > 0, let bufferedEnd, bufferedEnd.isFinite else {
            // No cache: a stream is opening, so any report before this one was another stream's.
            restart()
            return verdict
        }

        if origin != nil, bufferedEnd < last.end - 0.05 || (!flowing && totalBytes < last.bytes) {
            // The cache went back: the reports so far were another stream's.
            restart()
        }

        guard let origin else {
            origin = now
            last = (totalBytes, bufferedEnd)
            mark = (now, bufferedEnd, 0)
            received = 0
            seconds = []
            film = []
            // A segment whose end is in, or nearly in, is not timed by itself.
            next = ends.firstIndex { $0 - bufferedEnd > Self.shortestPart } ?? ends.count
            return verdict
        }

        received += max(0, totalBytes - last.bytes)
        last = (totalBytes, bufferedEnd)

        guard flowing || isOpen else { return verdict }

        let rate = flowing ? rate(now: now, origin: origin) : unreportedRate(at: now)

        // Spans whose end the cache has reached, or whose bytes are in, have arrived.
        while next < ends.count, arrived(next, bufferedEnd: bufferedEnd) {
            let took = now - mark.at
            let held = ends[next] - mark.end

            if took > Self.arrivalShare * held {
                verdict = tooSlow(segment: next, seconds: took, film: held, rate: rate)
                return verdict
            }

            seconds.append(took)
            film.append(held)
            // The next span's bytes start after this span's share at the stream's rate, or after what was added.
            mark = (now, ends[next], min(received, mark.bytes + expectedBytes(film: held)))
            next += 1
        }

        if next >= ends.count {
            verdict = .holds(seconds: seconds, film: film, bitsPerSecond: rate)
            return verdict
        }

        // The span being timed is not in yet: too slow once 90 percent of its film's play time has gone.
        let waited = now - mark.at
        let held = ends[next] - mark.end

        if waited > Self.arrivalShare * held {
            verdict = tooSlow(segment: next, seconds: waited, film: held, rate: rate)
        }

        return verdict
    }

    private func arrived(_ index: Int, bufferedEnd: Double) -> Bool {
        if bufferedEnd >= ends[index] - Self.endTolerance {
            return true
        }

        guard bitsPerSecond != nil else { return false }

        return Double(received - mark.bytes) >= Self.byteShare * Double(expectedBytes(film: ends[index] - mark.end))
    }

    /// What `film` seconds take at the new stream's bit rate, in bytes. Zero when the rate is not known.
    private func expectedBytes(film: Double) -> Int64 {
        guard let bitsPerSecond, film > 0 else { return 0 }

        return Int64(Double(bitsPerSecond) / 8 * film)
    }

    private mutating func restart() {
        guard origin != nil else { return }

        origin = nil
        received = 0
        restarts += 1
    }

    private func rate(now: TimeInterval, origin: TimeInterval) -> Int {
        let elapsed = now - origin

        guard elapsed > 0 else { return 0 }

        let rate = Double(received) * 8 / elapsed

        return rate.isFinite ? Int(min(rate, Double(Int32.max))) : 0
    }

    /// The rate when nothing has been added since the origin. The player reports a segment only once it is whole, so the
    /// bytes on their way are not known. They are fewer than the segment holds, and the link was no faster than it was
    /// for the first segment: the lower of the two.
    private func unreportedRate(at now: TimeInterval) -> Int {
        guard next < ends.count else { return firstRate ?? 0 }

        let waited = max(now - mark.at, 0.001)
        let most = bitsPerSecond.map { Int(min(Double($0) * (ends[next] - mark.end) / waited, Double(Int32.max))) }

        return [firstRate, most].compactMap(\.self).min() ?? 0
    }

    private func tooSlow(segment index: Int, seconds: Double, film: Double, rate: Int) -> Verdict {
        let ceiling = max(GratisSmartMaximumRules.floor, Int(Double(rate) * Self.rateShare))

        return .tooSlow(segment: index + 1, seconds: seconds, film: film, bitsPerSecond: rate, ceiling: ceiling)
    }
}

/// The ceiling learned from a step down, kept per device in UserDefaults with the time it was set. It applies to
/// every title for 12 hours and then expires. A background speed test an hour or more after the last stall can lift
/// it sooner.
enum GratisBitrateCeiling {

    struct Stored: Codable, Equatable {

        let bitsPerSecond: Int
        let setAt: Date
        /// The last stall while this ceiling was in force: the step down that set it, or a counted rebuffer of 0.7 s
        /// or more since. Missing in a ceiling stored before 2026-12-21, which then counts from `setAt`.
        var lastStallAt: Date?
        /// What was playing at the first step down of this ceiling. A speed test that shows the link carries this
        /// clears the ceiling. Missing when not known.
        var from: Int?
    }

    /// What a speed test did to the ceiling.
    enum Recovery: Equatable {

        /// No live ceiling, or under an hour since the last stall.
        case notDue
        /// The test did not show enough for the ceiling's next step up.
        case notEnough(usable: Int, needed: Int)
        case raised(from: Int, to: Int)
        case cleared(from: Int)
    }

    static let storageName = "gratis.smartMaximum.ceiling"

    /// 12 hours. A debug build can shorten it with the launch argument `-GratisCeilingLifetimeSeconds <n>`, so the
    /// expiry can be checked on the Apple TV without waiting.
    static var lifetime: TimeInterval {
        #if DEBUG
        let override = UserDefaults.standard.double(forKey: "GratisCeilingLifetimeSeconds")
        if override > 0 {
            return override
        }
        #endif
        return GratisSmartMaximumRules.ceilingLifetime
    }

    static func stored(in defaults: UserDefaults = .standard) -> Stored? {
        guard let data = defaults.data(forKey: storageName) else { return nil }

        return try? JSONDecoder().decode(Stored.self, from: data)
    }

    /// The ceiling in force, or nil when none was set or it has expired.
    static func live(at now: Date = .now, lifetime: TimeInterval = lifetime, in defaults: UserDefaults = .standard) -> Int? {
        guard let stored = stored(in: defaults) else { return nil }

        let age = now.timeIntervalSince(stored.setAt)

        guard age >= 0, age < lifetime else { return nil }

        return stored.bitsPerSecond
    }

    /// Stores a ceiling after a step down. `playing` is what was playing; a live ceiling keeps the `from` of its first
    /// step down.
    static func set(
        _ bitsPerSecond: Int,
        playing: Int? = nil,
        at now: Date = .now,
        lifetime: TimeInterval = lifetime,
        in defaults: UserDefaults = .standard
    ) {
        let earlier = live(at: now, lifetime: lifetime, in: defaults) != nil ? stored(in: defaults) : nil

        store(
            Stored(
                bitsPerSecond: max(GratisSmartMaximumRules.floor, bitsPerSecond),
                setAt: now,
                lastStallAt: now,
                from: earlier?.from ?? playing
            ),
            in: defaults
        )
    }

    /// A counted rebuffer of 0.7 s or more: a live ceiling waits another hour before a speed test can lift it.
    static func noteStall(at now: Date = .now, lifetime: TimeInterval = lifetime, in defaults: UserDefaults = .standard) {
        guard live(at: now, lifetime: lifetime, in: defaults) != nil, var stored = stored(in: defaults) else { return }

        stored.lastStallAt = now
        store(stored, in: defaults)
    }

    /// One hour. A debug build can shorten it with the launch argument `-GratisCeilingRecoveryWaitSeconds <n>`, so
    /// the recovery can be checked on the Apple TV without waiting.
    static var recoveryWait: TimeInterval {
        #if DEBUG
        let override = UserDefaults.standard.double(forKey: "GratisCeilingRecoveryWaitSeconds")
        if override > 0 {
            return override
        }
        #endif
        return GratisSmartMaximumRules.recoveryWait
    }

    /// A live ceiling whose last stall was at least `wait` ago: a speed test now can lift it.
    static func recoveryDue(
        at now: Date = .now,
        wait: TimeInterval = recoveryWait,
        lifetime: TimeInterval = lifetime,
        in defaults: UserDefaults = .standard
    ) -> Bool {
        guard live(at: now, lifetime: lifetime, in: defaults) != nil, let stored = stored(in: defaults) else { return false }

        return now.timeIntervalSince(stored.lastStallAt ?? stored.setAt) >= wait
    }

    /// What a speed test that measured `measured` bits per second does to `stored`. 70 percent of the test must be
    /// above 1.25 times the ceiling. Then the ceiling goes up to that 70 percent, or is cleared when that reaches what
    /// was playing at the first step down.
    static func recovery(
        for stored: Stored,
        measured: Int,
        at now: Date,
        wait: TimeInterval,
        lifetime: TimeInterval
    ) -> Recovery {
        let age = now.timeIntervalSince(stored.setAt)

        guard age >= 0, age < lifetime, now.timeIntervalSince(stored.lastStallAt ?? stored.setAt) >= wait else { return .notDue }

        let usable = Int(min(Double(max(measured, 0)) * GratisSmartMaximumRules.recoveryShare, Double(Int32.max)))
        let needed = Int(Double(stored.bitsPerSecond) * GratisSmartMaximumRules.recoveryMargin)

        guard usable > needed else { return .notEnough(usable: usable, needed: needed) }

        if let from = stored.from, usable >= from {
            return .cleared(from: stored.bitsPerSecond)
        }

        return .raised(from: stored.bitsPerSecond, to: usable)
    }

    /// Applies a speed test to the stored ceiling. A raised ceiling keeps its time set, so the 12 hours are not
    /// extended, and its last stall.
    @discardableResult
    static func recover(
        measured: Int,
        at now: Date = .now,
        wait: TimeInterval = recoveryWait,
        lifetime: TimeInterval = lifetime,
        in defaults: UserDefaults = .standard
    ) -> Recovery {
        guard let stored = stored(in: defaults) else { return .notDue }

        let result = recovery(for: stored, measured: measured, at: now, wait: wait, lifetime: lifetime)

        switch result {
        case .notDue, .notEnough:
            break

        case let .raised(_, to):
            var raised = Stored(bitsPerSecond: to, setAt: stored.setAt)
            raised.lastStallAt = stored.lastStallAt
            raised.from = stored.from
            store(raised, in: defaults)

        case .cleared:
            clear(in: defaults)
        }

        return result
    }

    private static func store(_ value: Stored, in defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: storageName)
        }
    }

    static func clear(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageName)
    }

    /// What a title starts at: the lower of the user's setting (or Auto's result) and a live ceiling.
    static func cap(_ requested: Int, live ceiling: Int?) -> Int {
        guard let ceiling else { return requested }

        return min(requested, ceiling)
    }
}

/// Auto's speed test results, kept per device. Auto uses the better of the last two from the past 3 hours, and does
/// not test at Play when one is under 15 minutes old.
struct GratisSpeedTestHistory: Codable, Equatable {

    struct Entry: Codable, Equatable {

        /// The cap the test gives Auto.
        let bitsPerSecond: Int
        let at: Date
        /// The speed measured, before the 70 percent and the 8 Mbps floor. Missing in a result stored before
        /// 2026-12-21.
        var measured: Int?
    }

    /// The bytes fetched first to open the connection; not timed.
    static let warmUpBytes = 500_000
    /// The bytes timed.
    static let timedBytes = 8_000_000
    /// The share of the measured speed that becomes the cap.
    static let share = 0.7
    /// A speed test alone never caps below this.
    static let testFloor = 8_000_000
    static let keepFor: TimeInterval = 3 * 3600
    static let freshFor: TimeInterval = 15 * 60

    static let storageName = "gratis.smartMaximum.speedTests"

    private(set) var entries: [Entry] = []

    /// 15 minutes. A debug build can shorten it with the launch argument `-GratisSpeedTestFreshSeconds <n>`, so a
    /// test on the Apple TV can run the background test twice in a few minutes.
    static var freshness: TimeInterval {
        #if DEBUG
        let override = UserDefaults.standard.double(forKey: "GratisSpeedTestFreshSeconds")
        if override > 0 {
            return override
        }
        #endif
        return freshFor
    }

    /// The speed one test measured, in bits per second.
    static func measured(bytes: Int, seconds: TimeInterval) -> Int {
        let measured = Double(bytes * 8) / max(seconds, 0.001)

        guard measured.isFinite else { return 0 }

        return Int(min(measured, Double(Int32.max)))
    }

    /// The cap one test gives: 70 percent of the measured speed, never below 8 Mbps.
    static func cap(bytes: Int, seconds: TimeInterval) -> Int {
        cap(measured: measured(bytes: bytes, seconds: seconds))
    }

    static func cap(measured: Int) -> Int {
        max(testFloor, Int(Double(measured) * share))
    }

    mutating func add(_ bitsPerSecond: Int, measured: Int? = nil, at now: Date) {
        entries.append(Entry(bitsPerSecond: bitsPerSecond, at: now, measured: measured))
        entries = Array(entries.suffix(2))
    }

    /// The better of the last two results from the past 3 hours.
    func best(at now: Date) -> Int? {
        entries
            .filter { now.timeIntervalSince($0.at) < Self.keepFor && now >= $0.at }
            .map(\.bitsPerSecond)
            .max()
    }

    /// A result under 15 minutes old exists: no test at Play, and no background test.
    func isFresh(at now: Date, freshFor: TimeInterval = Self.freshness) -> Bool {
        guard let last = entries.last else { return false }

        let age = now.timeIntervalSince(last.at)

        return age >= 0 && age < freshFor
    }

    static func load(from defaults: UserDefaults = .standard) -> GratisSpeedTestHistory {
        guard let data = defaults.data(forKey: storageName),
              let history = try? JSONDecoder().decode(GratisSpeedTestHistory.self, from: data)
        else { return GratisSpeedTestHistory() }

        return history
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageName)
        }
    }
}
