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
    /// A step down never goes below this.
    static let floor = 1_500_000
    /// A ceiling applies to every title on this device for this long.
    static let ceilingLifetime: TimeInterval = 12 * 3600

    /// The ceiling after a step down: the lower of 60 percent of what was playing and 75 percent of the measured
    /// throughput, never below 1.5 Mbps. What was playing is the cap sent to the server, or the source's own bitrate
    /// when that is lower. Either input may be missing; with neither, the floor.
    static func ceiling(capSent: Int?, sourceBitrate: Int?, throughput: Int?) -> Int {
        let playing = [capSent, sourceBitrate].compactMap(\.self).filter { $0 > 0 }.min()
        var candidates: [Double] = []

        if let playing {
            candidates.append(Double(playing) * playingShare)
        }

        if let throughput, throughput > 0 {
            candidates.append(Double(throughput) * throughputShare)
        }

        guard let lowest = candidates.min(), lowest.isFinite else { return floor }

        return max(floor, Int(lowest))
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

    private mutating func stepDown(at now: TimeInterval, reason: String) -> Decision {
        lastStepDown = now
        shortOnes = []

        return .stepDown(reason: reason)
    }
}

/// The ceiling learned from a step down, kept per device in UserDefaults with the time it was set. It applies to
/// every title for 12 hours and then expires.
enum GratisBitrateCeiling {

    struct Stored: Codable, Equatable {

        let bitsPerSecond: Int
        let setAt: Date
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

    static func set(_ bitsPerSecond: Int, at now: Date = .now, in defaults: UserDefaults = .standard) {
        let value = Stored(bitsPerSecond: max(GratisSmartMaximumRules.floor, bitsPerSecond), setAt: now)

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

        let bitsPerSecond: Int
        let at: Date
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

    /// The cap one test gives: 70 percent of the measured speed, never below 8 Mbps.
    static func cap(bytes: Int, seconds: TimeInterval) -> Int {
        let measured = Double(bytes * 8) / max(seconds, 0.001)

        guard measured.isFinite else { return testFloor }

        return max(testFloor, Int(min(measured * share, Double(Int32.max))))
    }

    mutating func add(_ bitsPerSecond: Int, at now: Date) {
        entries.append(Entry(bitsPerSecond: bitsPerSecond, at: now))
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
    func isFresh(at now: Date) -> Bool {
        guard let last = entries.last else { return false }

        let age = now.timeIntervalSince(last.at)

        return age >= 0 && age < Self.freshFor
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
