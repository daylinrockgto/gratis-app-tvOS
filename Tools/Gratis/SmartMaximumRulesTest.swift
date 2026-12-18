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
        speedTests()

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
            GratisSmartMaximumRules.ceiling(capSent: 360 * mbps, sourceBitrate: 60 * mbps, throughput: 10 * mbps) == 7_500_000,
            "Maximum, 60 Mbps file, 10 Mbps measured: 7.5 Mbps (75 percent of throughput)"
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

    static func speedTests() {
        check(GratisSpeedTestHistory.cap(bytes: 8_000_000, seconds: 1) == 44_800_000, "8 MB in 1 s = 64 Mbps, 70 percent = 44.8 Mbps")
        check(GratisSpeedTestHistory.cap(bytes: 8_000_000, seconds: 10) == 8_000_000, "8 MB in 10 s = 6.4 Mbps: held at 8 Mbps")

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
    }
}
