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

/// The step down checked during the reload (Daylin's decision of 2026-12-21). After a step down that a stall caused,
/// the new stream's first segments are timed as they arrive. If one takes longer to arrive than 90 percent of the time
/// it plays, the link cannot carry the new ceiling, so the next step is taken at once, without waiting for another
/// stall: 75 percent of the rate those segments arrived at, never below 1.5 Mbps. The decision comes within the first
/// two segments, and there is at most one such extra step for each stall.
///
/// A segment's arrival is read from the player's cache: it has arrived when the cached media reaches its end on the
/// title's clock. The first segment is timed from the new stream's first bytes; each later one from the arrival of the
/// one before. A segment still not in once 90 percent of its play time has gone is already too slow, so the decision
/// does not wait for it to finish.
struct GratisReloadCheck {

    /// A segment that takes longer than this share of its play time to arrive is too slow.
    static let arrivalShare = 0.9
    /// The extra step's ceiling is this share of the rate the segments arrived at.
    static let rateShare = 0.75
    /// The segments timed.
    static let segmentsTimed = 2
    /// The cache's end can stop just short of a segment's end (its last frame); this much short counts as arrived.
    static let endTolerance = 0.25

    enum Verdict: Equatable {

        case waiting
        /// Every timed segment arrived in time. `seconds`: how long each took. `bitsPerSecond`: the rate they came at.
        case holds(seconds: [Double], bitsPerSecond: Int)
        /// Segment `segment` (1 or 2) took, or had already taken, `seconds` to arrive, over 90 percent of `plays`.
        case tooSlow(segment: Int, seconds: Double, plays: Double, bitsPerSecond: Int, ceiling: Int)
    }

    /// Where the new stream starts on the title's clock: the start of its list's first segment.
    let listStart: Double
    /// The play time of the list's first segments, at most two.
    let segments: [Double]

    private(set) var verdict = Verdict.waiting
    /// The new stream's first bytes: when they were seen and the bytes then.
    private var origin: (at: TimeInterval, bytes: Int64)?
    /// When the segment being timed began to arrive.
    private var segmentBegan: TimeInterval = 0
    /// How long each segment that has arrived took.
    private var arrived: [Double] = []

    /// Nil without a segment to time.
    init?(listStart: Double, segments: [Double]) {
        let timed = Array(segments.prefix(Self.segmentsTimed))

        guard listStart.isFinite, !timed.isEmpty, timed.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }

        self.listStart = listStart
        self.segments = timed
    }

    /// One look at the new stream's cache: the end of the cached media on the title's clock and the bytes received
    /// so far. Call on every cache report, and again as time passes; a decided check keeps its verdict.
    mutating func observe(at now: TimeInterval, bufferedEnd: Double?, totalBytes: Int64?) -> Verdict {
        guard verdict == .waiting, let totalBytes, totalBytes > 0, let bufferedEnd, bufferedEnd.isFinite else { return verdict }

        if origin == nil {
            origin = (now, totalBytes)
            segmentBegan = now
        }

        guard let origin else { return verdict }

        // Segments whose end the cache has reached have arrived.
        while arrived.count < segments.count, bufferedEnd >= end(of: arrived.count) - Self.endTolerance {
            let index = arrived.count
            let took = now - segmentBegan
            arrived.append(took)
            segmentBegan = now

            if took > Self.arrivalShare * segments[index] {
                verdict = tooSlow(segment: index, seconds: took, now: now, origin: origin, bytes: totalBytes)
                return verdict
            }
        }

        if arrived.count == segments.count {
            verdict = .holds(seconds: arrived, bitsPerSecond: rate(now: now, origin: origin, bytes: totalBytes))
            return verdict
        }

        // The segment being timed is not in yet: too slow once 90 percent of its play time has gone.
        let index = arrived.count
        let waited = now - segmentBegan

        if waited > Self.arrivalShare * segments[index] {
            verdict = tooSlow(segment: index, seconds: waited, now: now, origin: origin, bytes: totalBytes)
        }

        return verdict
    }

    /// The end of segment `index` (from 0) on the title's clock.
    private func end(of index: Int) -> Double {
        listStart + segments.prefix(index + 1).reduce(0, +)
    }

    private func rate(now: TimeInterval, origin: (at: TimeInterval, bytes: Int64), bytes: Int64) -> Int {
        let seconds = now - origin.at

        guard seconds > 0 else { return 0 }

        let rate = Double(max(0, bytes - origin.bytes)) * 8 / seconds

        return rate.isFinite ? Int(min(rate, Double(Int32.max))) : 0
    }

    private func tooSlow(
        segment index: Int,
        seconds: Double,
        now: TimeInterval,
        origin: (at: TimeInterval, bytes: Int64),
        bytes: Int64
    ) -> Verdict {
        let bitsPerSecond = rate(now: now, origin: origin, bytes: bytes)
        let ceiling = max(GratisSmartMaximumRules.floor, Int(Double(bitsPerSecond) * Self.rateShare))

        return .tooSlow(segment: index + 1, seconds: seconds, plays: segments[index], bitsPerSecond: bitsPerSecond, ceiling: ceiling)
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
