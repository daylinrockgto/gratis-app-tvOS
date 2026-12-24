//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

// Tests Smart Maximum's rules on the Mac, without the app:
//
//   swiftc -parse-as-library Shared/Gratis/Playback/SmartMaximum/GratisSmartMaximumRules.swift \
//     Tools/Gratis/SmartMaximumRulesTest.swift -o /tmp/smart-maximum-rules && /tmp/smart-maximum-rules
//
// Prints one line for each check and exits 1 if any fails.

import Foundation

@main
enum SmartMaximumRulesTest {

    static var failures = 0

    static func check(_ condition: Bool, _ name: String) {
        print("\(condition ? "PASS" : "FAIL")  \(name)")
        if !condition {
            failures += 1
        }
    }

    /// Feeds the counter one update a tenth of a second apart, buffering or playing as `timeline` says.
    static func drive(
        _ counter: inout GratisRebufferCounter,
        from start: TimeInterval,
        to end: TimeInterval,
        buffering: Bool,
        playing: Bool = true
    ) -> [GratisRebufferCounter.Decision] {
        var decisions: [GratisRebufferCounter.Decision] = []
        var now = start

        while now < end - 0.0001 {
            let result = counter.update(playing: playing && !buffering, buffering: buffering, at: now, position: now)
            if result.decision != .none {
                decisions.append(result.decision)
            }
            now += 0.1
        }

        return decisions
    }

    static func main() {
        rebuffers()
        ceilings()
        storage()
        recovery()
        speedTests()
        firstSegments()
        holdLimits()
        heldStarts()
        reloadChecks()

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    static func rebuffers() {
        // The first load's buffering is not a rebuffer.
        var c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        var d = drive(&c, from: 0, to: 6, buffering: true, playing: false)
        check(d.isEmpty, "first load: 6 s of buffering before playback starts is not counted")

        // One rebuffer of 2.5 s or more steps down while it is still going.
        d += drive(&c, from: 6, to: 20, buffering: false)
        d += drive(&c, from: 20, to: 22.4, buffering: true)
        check(d.isEmpty, "a rebuffer of 2.4 s alone does not step down")
        d += drive(&c, from: 22.4, to: 23, buffering: true)
        check(d.count == 1, "the same rebuffer reaching 2.5 s steps down at once")

        // At most one step down every 30 s.
        c.loadBegan(at: 30)
        d = drive(&c, from: 30, to: 40, buffering: false)
        d += drive(&c, from: 40, to: 44, buffering: true)
        check(d.isEmpty, "a 4 s rebuffer 21 s after a step down does not step down again")
        d += drive(&c, from: 44, to: 60, buffering: false)
        d += drive(&c, from: 60, to: 63, buffering: true)
        check(d.count == 1, "a 3 s rebuffer 40 s after the last step down steps down")

        // Two shorter ones of 0.7 s or more within 2 minutes.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 10, buffering: false)
        d += drive(&c, from: 10, to: 11, buffering: true)
        d += drive(&c, from: 11, to: 60, buffering: false)
        check(d.isEmpty, "one rebuffer of 1 s does not step down")
        d += drive(&c, from: 60, to: 60.9, buffering: true)
        d += drive(&c, from: 60.9, to: 62, buffering: false)
        check(d.count == 1, "a second rebuffer of 0.9 s within 2 minutes steps down")

        // Two of them more than 2 minutes apart do not.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 10, buffering: false)
        d += drive(&c, from: 10, to: 11, buffering: true)
        d += drive(&c, from: 11, to: 140, buffering: false)
        d += drive(&c, from: 140, to: 141, buffering: true)
        d += drive(&c, from: 141, to: 150, buffering: false)
        check(d.isEmpty, "two rebuffers of 1 s 130 s apart do not step down")

        // Under 0.7 s does not count.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 10, buffering: false)
        for start in stride(from: 10.0, to: 70.0, by: 10.0) {
            d += drive(&c, from: start, to: start + 0.6, buffering: true)
            d += drive(&c, from: start + 0.6, to: start + 10, buffering: false)
        }
        check(d.isEmpty, "six rebuffers of 0.6 s do not step down")

        // Not within 4 s of a seek.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 20, buffering: false)
        c.seekBegan(at: 20)
        d += drive(&c, from: 20, to: 23.5, buffering: true)
        d += drive(&c, from: 23.5, to: 30, buffering: false)
        check(d.isEmpty, "a 3.5 s wait right after a seek is not counted")
        d += drive(&c, from: 30, to: 33, buffering: true)
        check(d.count == 1, "a 3 s rebuffer 10 s after the seek steps down")

        // Not within 4 s of a load (a quality change). The grace runs from the load, not from the first frame.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 1, buffering: false)
        d += drive(&c, from: 1, to: 4, buffering: true)
        d += drive(&c, from: 4, to: 10, buffering: false)
        check(d.isEmpty, "a rebuffer that starts 1 s after a quality change is not counted")

        // A seek drops a rebuffer under way.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 10, buffering: false)
        d += drive(&c, from: 10, to: 12, buffering: true)
        c.seekBegan(at: 12)
        d += drive(&c, from: 12, to: 13, buffering: true)
        d += drive(&c, from: 13, to: 20, buffering: false)
        check(d.isEmpty, "a rebuffer cut by a seek is not counted")

        // The finished rebuffer is reported with its length.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        _ = drive(&c, from: 0, to: 10, buffering: false)
        _ = drive(&c, from: 10, to: 11.5, buffering: true)
        let result = c.update(playing: true, buffering: false, at: 11.5, position: 11.5)
        check(
            result.finished.map { abs($0.seconds - 1.5) < 0.001 && $0.counted } == true,
            "a finished rebuffer is reported with its length (1.5 s) and as counted"
        )

        // A fresh transcode: 12 s to the first frame, then one more wait of 2.5 s just after it. That is the start,
        // not a stall (seen in the Simulator on 2026-12-18 right after a step down).
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 12, buffering: true, playing: false)
        d += drive(&c, from: 12, to: 12.5, buffering: false)
        d += drive(&c, from: 12.5, to: 15, buffering: true)
        let afterFirstFrame = c.update(playing: true, buffering: false, at: 15, position: 15)
        d += drive(&c, from: 15.1, to: 30, buffering: false)
        check(
            d.isEmpty && afterFirstFrame.finished.map { !$0.counted } == true,
            "a 2.5 s wait right after a new stream's first frame is not counted"
        )

        // A stall that starts inside the grace and goes on is counted from the end of the grace.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        d = drive(&c, from: 0, to: 1, buffering: false)
        d += drive(&c, from: 1, to: 6.4, buffering: true)
        check(d.isEmpty, "a stall from 1 s after the first frame: nothing by 6.4 s (2.4 s past the grace)")
        d += drive(&c, from: 6.4, to: 7, buffering: true)
        check(d.count == 1, "the same stall steps down at 6.5 s, 2.5 s past the grace")

        // Only the part after the grace is counted, and the log gets both.
        c = GratisRebufferCounter()
        c.loadBegan(at: 0)
        _ = drive(&c, from: 0, to: 1, buffering: false)
        _ = drive(&c, from: 1, to: 5.5, buffering: true)
        let partial = c.update(playing: true, buffering: false, at: 5.5, position: 5.5)
        check(
            partial.finished.map { abs($0.seconds - 4.5) < 0.001 && abs($0.countedSeconds - 1.5) < 0.001 } == true,
            "a 4.5 s wait from 1 s after the first frame: 1.5 s of it counted"
        )
    }

    static func ceilings() {
        let mbps = 1_000_000
        check(
            GratisSmartMaximumRules.ceiling(capSent: 360 * mbps, sourceBitrate: 60 * mbps, throughput: 10 * mbps) == 30_000_000,
            "Maximum, 60 Mbps file, 10 Mbps measured: 30 Mbps (75 percent of throughput is 7.5, raised to half of 60)"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 360 * mbps, sourceBitrate: 8_300_000, throughput: 2_500_000) == 4_150_000,
            "Maximum, 8.3 Mbps file, 2.5 Mbps measured: 4.15 Mbps (half of 8.3), was 1.9 before the half floor"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 4_150_000, sourceBitrate: 8_300_000, throughput: 2_500_000) == 2_075_000,
            "a second stall 30 s later at 4.15 Mbps: 2.075 Mbps (half of 4.15)"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 2_075_000, sourceBitrate: 8_300_000, throughput: 1_000_000) == 1_500_000,
            "a third at 2.075 Mbps with 1 Mbps measured: the 1.5 Mbps floor (half would be 1.04)"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 360 * mbps, sourceBitrate: 20 * mbps, throughput: 25 * mbps) == 12_000_000,
            "throughput high enough: 60 percent of what was playing, above the half floor"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 20 * mbps, sourceBitrate: 60 * mbps, throughput: 40 * mbps) == 12_000_000,
            "20 Mbps transcode, 40 Mbps measured: 12 Mbps (60 percent of the cap sent)"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 360 * mbps, sourceBitrate: 8 * mbps, throughput: nil) == 4_800_000,
            "no throughput: 60 percent of the source's own bitrate"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: 2 * mbps, sourceBitrate: nil, throughput: 1 * mbps) == 1_500_000,
            "never below 1.5 Mbps"
        )
        check(
            GratisSmartMaximumRules.ceiling(capSent: nil, sourceBitrate: nil, throughput: nil) == 1_500_000,
            "nothing known: the floor"
        )
    }

    static func storage() {
        let defaults = UserDefaults(suiteName: "SmartMaximumRulesTest")!
        defaults.removePersistentDomain(forName: "SmartMaximumRulesTest")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)

        check(GratisBitrateCeiling.live(at: t0, lifetime: 43200, in: defaults) == nil, "no ceiling stored: none in force")
        GratisBitrateCeiling.set(7_500_000, at: t0, in: defaults)
        check(
            GratisBitrateCeiling.live(at: t0.addingTimeInterval(3600), lifetime: 43200, in: defaults) == 7_500_000,
            "1 hour later: in force"
        )
        check(
            GratisBitrateCeiling.live(at: t0.addingTimeInterval(43199), lifetime: 43200, in: defaults) == 7_500_000,
            "11 h 59 min 59 s later: in force"
        )
        check(GratisBitrateCeiling.live(at: t0.addingTimeInterval(43200), lifetime: 43200, in: defaults) == nil, "12 hours later: expired")
        check(
            GratisBitrateCeiling.live(at: t0.addingTimeInterval(130), lifetime: 120, in: defaults) == nil,
            "a shortened lifetime (120 s) expires"
        )
        GratisBitrateCeiling.set(500_000, at: t0, in: defaults)
        check(GratisBitrateCeiling.live(at: t0, lifetime: 43200, in: defaults) == 1_500_000, "a ceiling is stored no lower than 1.5 Mbps")
        check(GratisBitrateCeiling.cap(360_000_000, live: 7_500_000) == 7_500_000, "a title starts at the lower: the ceiling")
        check(GratisBitrateCeiling.cap(4_000_000, live: 7_500_000) == 4_000_000, "a title starts at the lower: the setting")
        check(GratisBitrateCeiling.cap(360_000_000, live: nil) == 360_000_000, "no ceiling: the setting")
        defaults.removePersistentDomain(forName: "SmartMaximumRulesTest")
    }

    static func recovery() {
        let defaults = UserDefaults(suiteName: "SmartMaximumRulesTest")!
        defaults.removePersistentDomain(forName: "SmartMaximumRulesTest")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 43200
        let hour: TimeInterval = 3600

        // A step down from an 8.3 Mbps file to 4.15 Mbps.
        GratisBitrateCeiling.set(4_150_000, playing: 8_300_000, at: t0, lifetime: day, in: defaults)
        let first = GratisBitrateCeiling.stored(in: defaults)
        check(first?.from == 8_300_000 && first?.lastStallAt == t0, "a step down stores what was playing and the stall time")

        check(
            !GratisBitrateCeiling.recoveryDue(at: t0.addingTimeInterval(59 * 60), wait: hour, lifetime: day, in: defaults),
            "59 minutes after the stall: no recovery yet"
        )
        check(
            GratisBitrateCeiling.recover(measured: 900_000_000, at: t0.addingTimeInterval(59 * 60), wait: hour, lifetime: day, in: defaults)
                == .notDue,
            "a fast test 59 minutes after the stall changes nothing"
        )
        check(
            GratisBitrateCeiling.recoveryDue(at: t0.addingTimeInterval(hour), wait: hour, lifetime: day, in: defaults),
            "an hour after the stall: due"
        )

        // A second step down 30 s after the first keeps the first one's `from`.
        GratisBitrateCeiling.set(2_075_000, playing: 4_150_000, at: t0.addingTimeInterval(30), lifetime: day, in: defaults)
        check(GratisBitrateCeiling.stored(in: defaults)?.from == 8_300_000, "a second step down keeps what was playing at the first")

        // A counted rebuffer 20 minutes later moves the wait.
        GratisBitrateCeiling.noteStall(at: t0.addingTimeInterval(20 * 60), lifetime: day, in: defaults)
        check(
            !GratisBitrateCeiling.recoveryDue(at: t0.addingTimeInterval(70 * 60), wait: hour, lifetime: day, in: defaults),
            "a rebuffer 20 minutes in: not due 70 minutes in"
        )
        let t1 = t0.addingTimeInterval(20 * 60 + hour)
        check(GratisBitrateCeiling.recoveryDue(at: t1, wait: hour, lifetime: day, in: defaults), "due an hour after that rebuffer")

        // 2.075 Mbps times 1.25 is 2.59 Mbps. 70 percent of 3.5 Mbps is 2.45: not enough.
        check(
            GratisBitrateCeiling.recover(measured: 3_500_000, at: t1, wait: hour, lifetime: day, in: defaults)
                == .notEnough(usable: 2_450_000, needed: 2_593_750),
            "a 3.5 Mbps test does not lift a 2.075 Mbps ceiling (2.45 is not above 2.59)"
        )
        check(GratisBitrateCeiling.live(at: t1, lifetime: day, in: defaults) == 2_075_000, "and the ceiling is unchanged")

        // 70 percent of 6 Mbps is 4.2: above 2.59, under 8.3. Raised to 4.2.
        check(
            GratisBitrateCeiling.recover(measured: 6_000_000, at: t1, wait: hour, lifetime: day, in: defaults)
                == .raised(from: 2_075_000, to: 4_200_000),
            "a 6 Mbps test raises a 2.075 Mbps ceiling to 4.2 Mbps"
        )
        let raised = GratisBitrateCeiling.stored(in: defaults)
        check(
            raised?.bitsPerSecond == 4_200_000 && raised?.setAt == t0.addingTimeInterval(30) && raised?.from == 8_300_000,
            "the raised ceiling keeps its time set (the 12 hours are not extended) and what was playing"
        )

        // 70 percent of 12 Mbps is 8.4: above 4.2 times 1.25 and at least 8.3. Cleared.
        check(
            GratisBitrateCeiling
                .recover(measured: 12_000_000, at: t1, wait: hour, lifetime: day, in: defaults) == .cleared(from: 4_200_000),
            "a 12 Mbps test clears it: 8.4 Mbps reaches the 8.3 Mbps that was playing"
        )
        check(GratisBitrateCeiling.stored(in: defaults) == nil, "and nothing is stored")

        // An expired ceiling is not recovered, and a ceiling from before this change (no stall time, no `from`) counts
        // from its time set and is raised, never cleared.
        var old = GratisBitrateCeiling.Stored(bitsPerSecond: 4_000_000, setAt: t0)
        check(
            GratisBitrateCeiling.recovery(for: old, measured: 500_000_000, at: t0.addingTimeInterval(day), wait: hour, lifetime: day)
                == .notDue,
            "an expired ceiling: not due"
        )
        check(
            GratisBitrateCeiling.recovery(for: old, measured: 500_000_000, at: t0.addingTimeInterval(hour), wait: hour, lifetime: day)
                == .raised(from: 4_000_000, to: 350_000_000),
            "an older ceiling with no `from`: raised to 70 percent of the test"
        )
        old.lastStallAt = t0.addingTimeInterval(1800)
        check(
            GratisBitrateCeiling.recovery(for: old, measured: 500_000_000, at: t0.addingTimeInterval(hour), wait: hour, lifetime: day)
                == .notDue,
            "the wait counts from the last stall, not the time set"
        )

        // A stored ceiling written before the new fields existed still decodes.
        let legacy = #"{"bitsPerSecond":3000000,"setAt":0}"#.data(using: .utf8)!
        let decoded = try? JSONDecoder().decode(GratisBitrateCeiling.Stored.self, from: legacy)
        check(decoded?.bitsPerSecond == 3_000_000 && decoded?.lastStallAt == nil && decoded?.from == nil, "an older stored ceiling decodes")

        // noteStall with no live ceiling stores nothing.
        GratisBitrateCeiling.noteStall(at: t0, lifetime: day, in: defaults)
        check(GratisBitrateCeiling.stored(in: defaults) == nil, "a rebuffer with no ceiling stores nothing")
        defaults.removePersistentDomain(forName: "SmartMaximumRulesTest")
    }

    static func speedTests() {
        check(GratisSpeedTestHistory.cap(bytes: 8_000_000, seconds: 1) == 44_800_000, "8 MB in 1 s = 64 Mbps, 70 percent = 44.8 Mbps")
        check(GratisSpeedTestHistory.cap(bytes: 8_000_000, seconds: 10) == 8_000_000, "8 MB in 10 s = 6.4 Mbps: held at 8 Mbps")
        check(GratisSpeedTestHistory.measured(bytes: 8_000_000, seconds: 10) == 6_400_000, "and the speed measured is kept as 6.4 Mbps")

        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var h = GratisSpeedTestHistory()
        check(h.best(at: t0) == nil && !h.isFresh(at: t0), "no tests: nothing to use, not fresh")
        h.add(30_000_000, at: t0)
        h.add(20_000_000, at: t0.addingTimeInterval(1800))
        check(h.best(at: t0.addingTimeInterval(1900)) == 30_000_000, "the better of the last two")
        check(h.isFresh(at: t0.addingTimeInterval(1800 + 14 * 60)), "a test 14 minutes old is fresh")
        check(!h.isFresh(at: t0.addingTimeInterval(1800 + 16 * 60)), "a test 16 minutes old is not")
        h.add(10_000_000, at: t0.addingTimeInterval(3600))
        check(h.entries.count == 2 && h.best(at: t0.addingTimeInterval(3700)) == 20_000_000, "only the last two are kept")
        check(h.best(at: t0.addingTimeInterval(1800 + 3 * 3600 + 1)) == 10_000_000, "a result over 3 hours old is not used")
        check(h.best(at: t0.addingTimeInterval(3600 + 3 * 3600 + 1)) == nil, "all over 3 hours old: none")
        h.add(8_000_000, measured: 6_400_000, at: t0.addingTimeInterval(4000))
        check(h.entries.last?.measured == 6_400_000, "a result keeps the speed measured")
        check(h.isFresh(at: t0.addingTimeInterval(4100), freshFor: 120), "a shortened freshness (120 s): 100 s old is fresh")
        check(!h.isFresh(at: t0.addingTimeInterval(4130), freshFor: 120), "130 s old is not")
    }

    /// Feeds a reload check cache reports `every` seconds apart from `from` to `to`: media arrives at `mediaPerSecond`
    /// seconds of the title a second, and `bitsPerSecond` of data. The first report comes at `from`. Returns the verdict.
    static func feed(
        _ check: inout GratisReloadCheck,
        from: TimeInterval,
        to: TimeInterval,
        every: TimeInterval = 0.1,
        mediaPerSecond: Double,
        bitsPerSecond: Double
    ) -> GratisReloadCheck.Verdict {
        var now = from
        var verdict = GratisReloadCheck.Verdict.waiting
        while now <= to + 0.0001 {
            let end = check.listStart + mediaPerSecond * (now - from + every)
            let bytes = Int64(bitsPerSecond / 8 * (now - from + every)) + 1500
            verdict = check.observe(at: now, bufferedEnd: end, totalBytes: bytes)
            if verdict != .waiting {
                return verdict
            }
            now += every
        }
        return verdict
    }

    /// The first segment, timed by the app. Bytes come every 20 ms at `bitsPerSecond` from 100 s on until `bytes` are in,
    /// with a look between them as the app's deadline makes. Returns the verdict and when it came.
    static func arrive(film: Double, bytes: Int64, bitsPerSecond: Double) -> (GratisFirstSegment.Verdict, at: TimeInterval) {
        var segment = GratisFirstSegment(film: film)!
        var now = 100.0
        var sent: Int64 = 0

        while sent < bytes {
            let chunk = min(bytes - sent, max(1, Int64(bitsPerSecond / 8 * 0.02)))
            sent += chunk
            let verdict = segment.received(chunk, at: now)
            if verdict != .waiting {
                return (verdict, now)
            }
            if sent == bytes {
                return (segment.finished(at: now), now)
            }
            now += 0.02
        }

        return (segment.verdict, now)
    }

    /// A held stream that plays from `playsAt`, each segment in at the time given. Looks every 0.2 s for `seconds`.
    static func heldStart(playsAt: TimeInterval, segments: [(at: TimeInterval, end: Double)], from: Double, seconds: Double)
    -> (GratisHeldStart.End, at: TimeInterval, ahead: Double)? {
        let start = GratisHeldStart(film: 3, playsAt: playsAt)
        var now = playsAt

        while now < playsAt + seconds {
            let end = segments.last { $0.at <= now }?.end
            // The picture stands still when the film has run out.
            let position = min(from + now - playsAt, end ?? from)
            if let over = start.look(at: now, position: position, bufferedEnd: end) {
                return (over, now, (end ?? position) - position)
            }
            now += 0.2
        }

        return nil
    }

    static func heldStarts() {
        // slow5 on the Apple TV on 2026-12-23, after the extra step: segment 315 in before MPV opened the stream, the
        // next ones at these times after the stall. MPV stopped for its cache at 17.6, 19.4 and 22.3 s with film in hand.
        let slow: [(at: TimeInterval, end: Double)] = [
            (13.28, 948.95),
            (15.65, 951.95),
            (18.05, 954.95),
            (20.64, 957.95),
            (22.85, 960.95),
            (25.27, 963.95),
            (27.58, 966.95),
        ]
        var over = heldStart(playsAt: 13.30, segments: slow, from: 945.95, seconds: 40)
        check(
            over?.0 == .ready && (over?.at ?? 0) > 22.8 && (over?.at ?? 99) < 25.5,
            "held start: the TV slow5 plays through until enough is in hand (\(String(describing: over)))"
        )

        // t2x the same day: 2.28 s for the first segment, then the link recovers.
        over = heldStart(
            playsAt: 0,
            segments: [(0, 948.95), (2.2, 951.95), (3.1, 954.95), (4, 957.95)],
            from: 945.95,
            seconds: 40
        )
        check(
            over?.0 == .ready && (over?.at ?? 99) < 3.4,
            "held start: t2x has enough after its third segment (\(String(describing: over)))"
        )

        // The link dies after the second segment: MPV stops when the film is at its end, not before.
        over = heldStart(playsAt: 0, segments: [(0, 948.95), (2.2, 951.95)], from: 945.95, seconds: 40)
        check(
            over?.0 == .ranOut && abs((over?.at ?? 0) - 5.9) < 0.3,
            "held start: the film runs out at 6 s of play (\(String(describing: over)))"
        )

        // Each segment only just in time, so never enough in hand: MPV stops for its cache again after 30 s.
        over = heldStart(playsAt: 0, segments: (0 ..< 20).map { (Double($0) * 2.95, 948.95 + Double($0) * 3) }, from: 945.95, seconds: 40)
        check(over?.0 == .limit && abs((over?.at ?? 0) - 30) < 0.3, "held start: 30 s at most (\(String(describing: over)))")

        check(
            GratisHeldStart(film: 3, playsAt: 5).look(at: 5.2, position: 948.9, bufferedEnd: 948.95) == nil,
            "held start: nothing has run out before it plays"
        )
    }

    static func firstSegments() {
        let film = 3.003

        for (seconds, wait) in [(0.1, 0.0), (2.2, 0.0), (2.59, 0.19), (2.7, 0.3), (3.4, 1.4), (9.0, 3.0)] {
            let delay = GratisFirstSegment.startDelay(seconds: seconds, film: 3)
            check(
                abs(delay - wait) < 0.01,
                "first segment: in after \(seconds) s, the stream plays \(wait) s after MPV opens it (\(delay))"
            )
        }

        check(GratisFirstSegment(film: 0) == nil, "first segment: 0 s of film, nothing to time")

        // Tuesday's slow5 on the Apple TV: segment 315, 1,614,742 bytes, took 5.19 s from its first byte at 2.5 Mbps.
        // MPV's report came with the whole segment, so the extra step came late. Now it is decided at 2.70 s.
        var (v, at) = arrive(film: film, bytes: 1_614_742, bitsPerSecond: 1_614_742 * 8 / 5.19)
        if case let .tooSlow(seconds, rate, ceiling) = v {
            check(
                seconds >= 0.9 * film && seconds < 0.9 * film + 0.03 && abs(at - 100 - seconds) < 0.001,
                "first segment: the TV slow5 is too slow at its deadline (\(seconds) s)"
            )
            check(abs(rate - 2_489_000) < 30000, "first segment: the TV slow5 at 2.5 Mbps (\(rate))")
            check(abs(ceiling - 1_867_000) < 25000, "first segment: the TV slow5's next ceiling, 1.87 Mbps (\(ceiling))")
        } else {
            check(false, "first segment: the TV slow5 is too slow (got \(v))")
        }

        // The stream after that step: segment 314, 686,834 bytes in 2.13 s. It holds.
        (v, at) = arrive(film: film, bytes: 686_834, bitsPerSecond: 686_834 * 8 / 2.13)
        if case let .holds(seconds, rate) = v {
            check(
                abs(seconds - 2.13) < 0.05 && abs(rate - 2_580_000) < 50000,
                "first segment: after the extra step it holds (\(seconds) s, \(rate))"
            )
        } else {
            check(false, "first segment: after the extra step it holds (got \(v))")
        }

        // t2x: 6 Mbps after the step down. 2.15 s for 3 s of film: it holds.
        (v, at) = arrive(film: film, bytes: 1_614_742, bitsPerSecond: 6_000_000)
        if case let .holds(seconds, rate) = v {
            check(abs(seconds - 2.15) < 0.05 && abs(rate - 6_000_000) < 100_000, "first segment: t2x holds (\(seconds) s, \(rate))")
        } else {
            check(false, "first segment: t2x holds (got \(v))")
        }

        // Blip: full speed after the step down.
        (v, at) = arrive(film: film, bytes: 1_614_742, bitsPerSecond: 200_000_000)
        if case let .holds(seconds, _) = v {
            check(seconds < 0.1, "first segment: blip holds (\(seconds) s)")
        } else {
            check(false, "first segment: blip holds (got \(v))")
        }

        // In one piece: it holds, at a rate that is not zero.
        var one = GratisFirstSegment(film: film)!
        _ = one.received(1_614_742, at: 100)
        if case let .holds(_, rate) = one.finished(at: 100.05) {
            check(rate > 100_000_000, "first segment: in one piece, holds (\(rate))")
        } else {
            check(false, "first segment: in one piece, holds")
        }

        // The server's start does not count: no first byte for 20 s, then a fast segment.
        var late = GratisFirstSegment(film: film)!
        check(late.deadline == nil && late.look(at: 120) == .waiting, "first segment: no byte yet, no deadline, however long")
        _ = late.received(1000, at: 120)
        check(abs(late.deadline! - 122.7027) < 0.001, "first segment: the deadline is 90 percent of the film after its first byte")
        _ = late.received(1_600_000, at: 120.4)
        if case .holds = late.finished(at: 120.5) {
            check(true, "first segment: timed from its first byte")
        } else {
            check(false, "first segment: timed from its first byte")
        }

        // It stops after its first bytes: too slow at the deadline with no more data, at the floor.
        var stopped = GratisFirstSegment(film: film)!
        _ = stopped.received(20000, at: 100)
        check(stopped.look(at: 102.6) == .waiting, "first segment: 2.6 s with nothing more, waiting")
        if case let .tooSlow(seconds, rate, ceiling) = stopped.look(at: 102.71) {
            check(
                seconds < 2.72 && rate == 0 && ceiling == 1_500_000,
                "first segment: nothing after the first bytes, the floor (\(ceiling))"
            )
        } else {
            check(false, "first segment: nothing after the first bytes is too slow")
        }
        let kept = stopped.verdict
        _ = stopped.received(5_000_000, at: 103)
        check(stopped.finished(at: 103) == kept, "first segment: a verdict is kept")
    }

    static func holdLimits() {
        check(GratisSmartMaximumRules.holdLimit == 15, "hold limit: 15 s")

        // The stream's first segment never comes. The hold began at 100 s.
        var never = GratisHoldLimit(beganAt: 100)
        check(never.look(at: 100) == .held && never.look(at: 114.99) == .held, "hold limit: not reached before 15 s")
        check(abs(never.remaining(at: 104) - 11) < 0.001, "hold limit: 4 s into the hold, 11 s are left")
        check(!never.takesNoteDown, "hold limit: the note stays up while the stream is held")
        check(never.look(at: 115) == .released(seconds: 15), "hold limit: reached at 15 s with nothing in")
        check(never.takesNoteDown, "hold limit: the note comes down at the release")
        check(never.remaining(at: 130) == 0, "hold limit: nothing is left after it")
        never.end()
        check(never.look(at: 300) == .released(seconds: 15) && never.takesNoteDown, "hold limit: a release is kept")
        check(never.verdict == .released(seconds: 15), "hold limit: a released hold is no longer held, so a slow segment takes no step")

        // A look that comes late releases then, with the time held.
        var late = GratisHoldLimit(beganAt: 100)
        if case let .released(seconds) = late.look(at: 115.3) {
            check(abs(seconds - 15.3) < 0.001, "hold limit: a late look releases with the seconds held (\(seconds))")
        } else {
            check(false, "hold limit: a late look releases")
        }

        // slow5 on the Apple TV on 2026-12-23: the stream after the extra step played 6 s after that step, so its segment
        // was in before then. No limit for it.
        var inTime = GratisHoldLimit(beganAt: 100)
        check(inTime.look(at: 105.9) == .held, "hold limit: held until the segment is in")
        inTime.end()
        check(
            inTime.look(at: 115) == .ended && inTime.look(at: 500) == .ended,
            "hold limit: not applied once the segment is in"
        )
        check(!inTime.takesNoteDown, "hold limit: a hold that ends with its segment in leaves the note to the stream")

        // The first held stream is too slow 5.5 s into its hold and the extra step is taken: the stream after it has 15 s
        // of its own, from that step.
        var first = GratisHoldLimit(beganAt: 100)
        first.end()
        var second = GratisHoldLimit(beganAt: 105.5, stallHoldBegan: first.stallHoldBegan)
        check(second.clockOrigin == 105.5 && second.releaseAt == 120.5, "hold limit: restarts at the extra step")
        check(second.stallHoldBegan == 100, "hold limit: the stall's first hold is kept, for the other reading")
        check(
            GratisHoldLimit(beganAt: 100, stallHoldBegan: 120).stallHoldBegan == 100,
            "hold limit: the stall's first hold is never after this one"
        )
        check(
            second.look(at: 115.1) == .held,
            "hold limit: 15 s after the stall's first hold, the stream after the extra step is still held"
        )
        check(second.look(at: 120.5) == .released(seconds: 15), "hold limit: released 15 s after the extra step")
        check(first.look(at: 200) == .ended, "hold limit: the stream the extra step replaced is not released")

        // The release comes before the note's own limit, which starts at the same step: the release takes the note down.
        check(
            GratisSmartMaximumRules.holdLimit < GratisSmartMaximumRules.noteLimit,
            "hold limit: the release comes before the note's own 20 s"
        )
    }

    static func reloadChecks() {
        let start = 945.945
        let three = [3.003, 3.003, 3.003]

        check(GratisReloadCheck(listStart: start, segments: []) == nil, "reload check: no segment, no check")
        check(GratisReloadCheck(listStart: start, segments: [0]) == nil, "reload check: a segment of 0 s, no check")
        check(GratisReloadCheck(listStart: start, segments: three)?.segments.count == 2, "reload check: two segments timed")

        // A link that carries the new stream easily: each 3 s segment in about 0.5 s.
        var c = GratisReloadCheck(listStart: start, segments: three)!
        var v = feed(&c, from: 100, to: 110, mediaPerSecond: 6, bitsPerSecond: 25_000_000)
        if case let .holds(seconds, film, rate) = v {
            check(seconds.count == 2 && seconds.allSatisfy { $0 <= 0.6 }, "reload check: fast segments hold (\(seconds))")
            check(abs(film.reduce(0, +) - (6.006 - 0.6)) < 0.01, "reload check: the spans cover the film from the first report")
            check(rate > 20_000_000 && rate < 30_000_000, "reload check: the rate is the data over the time (\(rate))")
        } else {
            check(false, "reload check: fast segments hold (got \(v))")
        }

        // Monday's slow link: 2.5 Mbps under a 4.2 Mbps stream, so 0.6 s of film a second. The first segment is not in
        // by 90 percent of its film's play time: too slow then, without waiting for it to finish.
        c = GratisReloadCheck(listStart: start, segments: three)!
        v = feed(&c, from: 100, to: 120, mediaPerSecond: 2.5 / 4.2, bitsPerSecond: 2_500_000)
        if case let .tooSlow(segment, seconds, film, rate, ceiling) = v {
            check(segment == 1, "reload check: 2.5 Mbps under 4.2 Mbps, segment 1 is too slow")
            check(
                seconds > 0.9 * film && seconds < 0.9 * film + 0.15,
                "reload check: decided at 90 percent of its film (\(seconds) s for \(film) s)"
            )
            check(abs(rate - 2_500_000) < 100_000, "reload check: arrival rate 2.5 Mbps (\(rate))")
            check(abs(ceiling - 1_875_000) < 80000, "reload check: new ceiling 75 percent of it, 1.875 Mbps (\(ceiling))")
        } else {
            check(false, "reload check: 2.5 Mbps under 4.2 Mbps is too slow (got \(v))")
        }

        // Just in time: each segment in 2.6 s, under 2.7 s.
        c = GratisReloadCheck(listStart: start, segments: three)!
        v = feed(&c, from: 100, to: 110, mediaPerSecond: 3.003 / 2.6, bitsPerSecond: 4_800_000)
        if case let .holds(seconds, film, _) = v {
            check(zip(seconds, film).allSatisfy { $0 <= 0.9 * $1 }, "reload check: segments of 2.6 s hold (\(seconds))")
        } else {
            check(false, "reload check: segments of 2.6 s hold (got \(v))")
        }

        // The first segment fast, then the cache grows by bytes but no film: segment 2 too slow 2.7 s after segment 1.
        c = GratisReloadCheck(listStart: start, segments: three)!
        v = feed(&c, from: 100, to: 100.6, mediaPerSecond: 6, bitsPerSecond: 25_000_000)
        check(v == .waiting, "reload check: after segment 1 only, waiting")
        var later = GratisReloadCheck.Verdict.waiting
        var now = 100.6
        var bytes: Int64 = 2_300_000
        while now < 106, later == .waiting {
            now += 0.1
            bytes += 1000
            later = c.observe(at: now, bufferedEnd: start + 4.2, totalBytes: bytes)
        }
        if case let .tooSlow(segment, seconds, film, _, _) = later {
            check(
                segment == 2 && abs(film - 3.003) < 0.01 && seconds > 2.7 && seconds < 3.1,
                "reload check: segment 2 stalls, too slow near 2.7 s (\(seconds) s)"
            )
        } else {
            check(false, "reload check: segment 2 stalls, too slow (got \(later))")
        }

        // A very slow link: the new ceiling never goes below 1.5 Mbps.
        c = GratisReloadCheck(listStart: start, segments: three)!
        v = feed(&c, from: 100, to: 120, mediaPerSecond: 0.25, bitsPerSecond: 1_000_000)
        if case let .tooSlow(_, _, _, _, ceiling) = v {
            check(ceiling == 1_500_000, "reload check: 1 Mbps gives the 1.5 Mbps floor (\(ceiling))")
        } else {
            check(false, "reload check: 1 Mbps is too slow (got \(v))")
        }

        // No data yet: no decision, however long.
        c = GratisReloadCheck(listStart: start, segments: three)!
        check(c.observe(at: 100, bufferedEnd: nil, totalBytes: nil) == .waiting, "reload check: no cache report, waiting")
        check(c.observe(at: 130, bufferedEnd: start, totalBytes: 0) == .waiting, "reload check: no bytes after 30 s, waiting")

        // A decided check keeps its verdict.
        c = GratisReloadCheck(listStart: start, segments: three)!
        v = feed(&c, from: 100, to: 120, mediaPerSecond: 2.5 / 4.2, bitsPerSecond: 2_500_000)
        check(c.observe(at: 140, bufferedEnd: start + 10, totalBytes: 90_000_000) == v, "reload check: a verdict is kept")

        // The cache ending a frame short of the segment's end counts as arrived.
        c = GratisReloadCheck(listStart: start, segments: [3.003, 3.003])!
        _ = c.observe(at: 100, bufferedEnd: start + 0.1, totalBytes: 10000)
        _ = c.observe(at: 100.5, bufferedEnd: start + 2.96, totalBytes: 1_500_000)
        v = c.observe(at: 101, bufferedEnd: start + 5.96, totalBytes: 3_000_000)
        if case .holds = v {
            check(true, "reload check: a cache end 0.04 s short of each segment's end counts as arrived")
        } else {
            check(false, "reload check: a cache end 0.04 s short counts as arrived (got \(v))")
        }

        // The old stream's cache in the first reports (60 MB, its end past both segments): nothing is decided on it, however
        // long it stays; the new stream's first report starts the timing again, and its slow link is caught.
        c = GratisReloadCheck(listStart: start, segments: three)!
        var t = 100.0
        while t < 104 {
            check(
                c.observe(at: t, bufferedEnd: start + 9, totalBytes: 60_000_000) == .waiting,
                "reload check: stale report at +\(Int((t - 100) * 10)) ds, waiting"
            )
            t += 1
        }
        v = feed(&c, from: 104, to: 120, mediaPerSecond: 2.5 / 4.2, bitsPerSecond: 2_500_000)
        if case let .tooSlow(segment, seconds, _, rate, _) = v {
            check(
                segment == 1 && seconds < 3 && abs(rate - 2_500_000) < 100_000,
                "reload check: after the old stream's reports, timed from the new stream's (\(seconds) s, \(rate))"
            )
        } else {
            check(false, "reload check: after the old stream's reports, the slow link is caught (got \(v))")
        }

        // The first report comes with 2.5 s of segment 1 in (opening read it): its last 0.5 s is timed with segment 2.
        c = GratisReloadCheck(listStart: start, segments: three)!
        _ = c.observe(at: 100, bufferedEnd: start + 2.5, totalBytes: 1_300_000)
        v = .waiting
        t = 100
        while t < 110, v == .waiting {
            t += 0.1
            v = c.observe(at: t, bufferedEnd: start + 2.5 + 6 * (t - 100), totalBytes: 1_300_000 + Int64(3_000_000 * (t - 100)))
        }
        if case let .holds(seconds, film, _) = v {
            check(seconds.count == 1 && abs(film[0] - 3.506) < 0.01, "reload check: a 0.5 s remainder is timed with segment 2 (\(film))")
        } else {
            check(false, "reload check: a 0.5 s remainder is timed with segment 2 (got \(v))")
        }

        // Both segments in before the first report, and the cache still growing: holds, untimed.
        c = GratisReloadCheck(listStart: start, segments: three)!
        _ = c.observe(at: 100, bufferedEnd: start + 6.5, totalBytes: 3_300_000)
        v = c.observe(at: 100.25, bufferedEnd: start + 7, totalBytes: 3_500_000)
        check(
            v == .holds(seconds: [], film: [], bitsPerSecond: 6_400_000),
            "reload check: both segments in before the first report hold (\(v))"
        )

        // Tuesday's blip in the Simulator: once playing, the cache dropped the packets before the play position, so its
        // bytes fell from 2.73 MB to 1.90 MB while segment 2 came in. That is not a new stream: no restart, and the rate
        // counts only what was added.
        c = GratisReloadCheck(listStart: start, segments: three)!
        let blip: [(TimeInterval, Double, Int64)] = [
            (32.867, 2.85, 1_461_712),
            (33.115, 4.86, 2_730_320),
            (33.119, 4.86, 2_726_752),
            (33.335, 4.86, 2_555_088),
            (34.315, 5.84, 1_979_424),
        ]
        v = .waiting
        for (at, end, bytes) in blip {
            v = c.observe(at: at, bufferedEnd: start + end, totalBytes: bytes)
        }
        if case let .holds(seconds, _, rate) = v {
            let expected = Int(Double(2_730_320 - 1_461_712) * 8 / (34.315 - 32.867))
            check(
                c.restarts == 0 && seconds.count == 1 && abs(rate - expected) < 1000,
                "reload check: bytes falling once playing are not a restart; rate from the bytes added (\(rate), restarts \(c.restarts))"
            )
        } else {
            check(false, "reload check: bytes falling once playing, holds (got \(v), restarts \(c.restarts))")
        }

        // The old stream's reports still growing (its last bytes in), then no cache while the new stream opens, then the
        // new stream on a slow link: timed from the new stream's first report, at its own rate.
        c = GratisReloadCheck(listStart: start, segments: three)!
        _ = c.observe(at: 99, bufferedEnd: start + 1.0, totalBytes: 60_000_000)
        _ = c.observe(at: 99.25, bufferedEnd: start + 1.1, totalBytes: 60_080_000)
        check(c.flowing, "reload check: the old stream's growing reports look like data")
        check(c.observe(at: 99.5, bufferedEnd: nil, totalBytes: nil) == .waiting, "reload check: no cache, waiting")
        v = feed(&c, from: 104, to: 120, mediaPerSecond: 2.5 / 4.2, bitsPerSecond: 2_500_000)
        if case let .tooSlow(segment, seconds, _, rate, _) = v {
            check(
                c.restarts == 1 && segment == 1 && seconds < 3 && abs(rate - 2_500_000) < 100_000,
                "reload check: no cache starts the timing again (\(seconds) s, \(rate), restarts \(c.restarts))"
            )
        } else {
            check(false, "reload check: after no cache, the slow link is caught (got \(v))")
        }

        // Tuesday's blip on the Apple TV: both segments in 3.75 s after the step (the relay's log), but MPV's cache end
        // stayed at segment 1's end (948.95 s) for 2.7 s after segment 2's bytes were in. With the stream's rate known,
        // the bytes show segment 2 in: it holds. Without it, the cache end alone calls it too slow.
        let tvStart = 945.945
        let tvBlip: [(TimeInterval, Double, Int64)] = [(58.275, 948.82, 1_305_312), (58.413, 948.95, 2_810_464)]
        c = GratisReloadCheck(listStart: tvStart, segments: three, bitsPerSecond: 4_200_000)!
        v = .waiting
        for (at, end, bytes) in tvBlip {
            v = c.observe(at: at, bufferedEnd: end, totalBytes: bytes)
        }
        t = 58.413
        while t < 62, v == .waiting {
            t += 0.25
            v = c.observe(at: t, bufferedEnd: 948.95, totalBytes: 2_810_464)
        }
        if case let .holds(seconds, _, _) = v {
            check(seconds.count == 1 && seconds[0] < 0.2, "reload check: the TV blip holds by its bytes (\(seconds))")
        } else {
            check(false, "reload check: the TV blip holds by its bytes (got \(v))")
        }
        c = GratisReloadCheck(listStart: tvStart, segments: three)!
        v = .waiting
        for (at, end, bytes) in tvBlip {
            v = c.observe(at: at, bufferedEnd: end, totalBytes: bytes)
        }
        t = 58.413
        while t < 62, v == .waiting {
            t += 0.25
            v = c.observe(at: t, bufferedEnd: 948.95, totalBytes: 2_810_464)
        }
        if case .tooSlow = v {
            check(true, "reload check: without the stream's rate, the TV blip's cache end alone reads too slow")
        } else {
            check(false, "reload check: without the stream's rate, the cache end alone reads too slow (got \(v))")
        }

        // Tuesday's slow5 on the Apple TV: segment 2's bytes came 4.9 s after the first report. Still too slow with the
        // stream's rate known, at the rate they came.
        c = GratisReloadCheck(listStart: tvStart, segments: three, bitsPerSecond: 4_200_000)!
        _ = c.observe(at: 57.249, bufferedEnd: 948.82, totalBytes: 1_305_312)
        v = .waiting
        t = 57.249
        while t < 62, v == .waiting {
            t += 0.25
            v = c.observe(at: t, bufferedEnd: 948.82, totalBytes: 1_305_312)
        }
        check(v == .waiting, "reload check: no bytes added, no decision (got \(v))")
        v = c.observe(at: 62.122, bufferedEnd: 950.78, totalBytes: 2_804_048)
        if case let .tooSlow(segment, seconds, _, rate, ceiling) = v {
            check(
                segment == 2 && abs(seconds - 4.873) < 0.01 && abs(rate - 2_460_000) < 20000 && abs(ceiling - 1_845_000) < 20000,
                "reload check: the TV slow5, segment 2 too slow at 2.5 Mbps (\(seconds) s, \(rate), \(ceiling))"
            )
        } else {
            check(false, "reload check: the TV slow5 is too slow (got \(v))")
        }

        // The same with the new stream known to be open and its first segment timed by the app: segment 2 is too slow at
        // its deadline, 2.7 s after segment 1, not when its bytes are reported 4.9 s after. Nothing of it has been
        // reported, so the rate is no more than the first segment's.
        c = GratisReloadCheck(listStart: tvStart, segments: three, bitsPerSecond: 4_200_000, firstRate: 4_600_000)!
        t = 57.249
        v = c.observe(at: t, bufferedEnd: 948.82, totalBytes: 1_305_312, isOpen: true)
        while t < 62, v == .waiting {
            t += 0.05
            v = c.observe(at: t, bufferedEnd: 948.82, totalBytes: 1_305_312, isOpen: true)
        }
        if case let .tooSlow(segment, seconds, film, rate, ceiling) = v {
            check(
                segment == 2 && seconds > 0.9 * film && seconds < 0.9 * film + 0.06 && t < 60.2,
                "reload check: an open stream's segment 2 is too slow at its deadline (\(seconds) s for \(film) s)"
            )
            check(
                rate <= 4_600_000 && ceiling < 3_600_000 && ceiling >= 1_500_000,
                "reload check: with nothing of segment 2 reported, the rate is no more than segment 1's (\(rate), \(ceiling))"
            )
        } else {
            check(false, "reload check: an open stream's segment 2 is too slow at its deadline (got \(v))")
        }

        // Open, and segment 2 reported in time: it holds.
        c = GratisReloadCheck(listStart: tvStart, segments: three, bitsPerSecond: 1_870_000, firstRate: 2_580_000)!
        _ = c.observe(at: 20, bufferedEnd: 945.9, totalBytes: 686_834, isOpen: true)
        _ = c.observe(at: 20.1, bufferedEnd: 948.95, totalBytes: 686_834, isOpen: true)
        check(
            c.observe(at: 21.9, bufferedEnd: 948.95, totalBytes: 686_834, isOpen: true) == .waiting,
            "reload check: open, 1.8 s into segment 2, waiting"
        )
        if case .holds = c.observe(at: 22.0, bufferedEnd: 951.95, totalBytes: 1_310_551, isOpen: true) {
            check(true, "reload check: open, segment 2 in after 1.9 s, holds")
        } else {
            check(false, "reload check: open, segment 2 in after 1.9 s, holds")
        }

        // The counter's own spacing: after the extra step, the next step down waits 30 s from it.
        var counter = GratisRebufferCounter()
        counter.loadBegan(at: 0)
        _ = drive(&counter, from: 0, to: 6, buffering: false)
        counter.stepTaken(at: 6)
        var d = drive(&counter, from: 6, to: 12, buffering: false)
        d += drive(&counter, from: 12, to: 16, buffering: true)
        check(d.isEmpty, "a 4 s rebuffer 6 s after the extra step does not step down again")
        d = drive(&counter, from: 16, to: 40, buffering: false)
        d += drive(&counter, from: 40, to: 43, buffering: true)
        check(d.count == 1, "a 3 s rebuffer 34 s after the extra step steps down")
    }
}
