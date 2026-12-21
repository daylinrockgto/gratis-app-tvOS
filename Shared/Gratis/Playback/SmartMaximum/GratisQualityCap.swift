//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import FactoryKit
import Foundation
import Get
import JellyfinAPI
import Logging

/// The bitrate cap sent to the server when a title is resolved: the user's setting (or Auto's result), lowered to a
/// live Smart Maximum ceiling. Also Auto's speed test.
///
/// Upstream's Auto timed one request of the chosen test size at Play and used all of the result, with nothing kept.
/// A cold connection, or a short request on a fast link, measured low, and the title then transcoded for no reason.
/// Here a small request opens the connection first, 8 MB is timed, 70 percent of the result is used, and a test alone
/// never caps below 8 Mbps. Results are kept: Play uses the better of the last two from the past 3 hours and does not
/// test when one is under 15 minutes old. Home and a title's page run the test in the background instead.
///
/// The same background test lifts a Smart Maximum ceiling once the link has recovered, in Maximum too: when a ceiling
/// is live and its last stall was an hour or more ago, and 70 percent of the test is above 1.25 times the ceiling.
@MainActor
enum GratisQualityCap {

    /// The cap sent with the last playback request. Smart Maximum's step down reads it as part of "what was playing".
    private(set) static var lastSent: Int?

    private static var backgroundTest: Task<Void, Never>?
    private static var backgroundGeneration = 0

    #if DEBUG
    private static var debugCeilingHandled = false
    #endif

    /// Replaces upstream's `getMaxBitrate`. Called once for each resolve: a title starting, a step down, a quality
    /// or version pick, a retry.
    static func maxBitrate(requested: PlaybackBitrate, userSession: UserSession) async throws -> Int {
        // A test running in the background must not compete with the stream that is starting.
        cancelBackgroundTest()
        GratisNetworkLink.start()

        let logger = Logger.swiftfin()
        handleDebugCeilingArguments()

        let base = requested == .auto
            ? try await autoBitrate(userSession: userSession, logger: logger)
            : requested.rawValue

        let ceiling = GratisBitrateCeiling.live()
        let cap = GratisBitrateCeiling.cap(base, live: ceiling)
        lastSent = cap

        if let ceiling {
            logger.notice(
                "Smart Maximum: cap \(mbps(cap)) (setting \(requested.displayTitle) \(mbps(base)), live ceiling \(mbps(ceiling)))"
            )
        } else {
            logger.info("Smart Maximum: cap \(mbps(cap)) (setting \(requested.displayTitle), no ceiling)")
        }

        return cap
    }

    /// Auto at Play: no test when one under 15 minutes old exists; otherwise one test now. Then the better of the
    /// last two results from the past 3 hours.
    private static func autoBitrate(userSession: UserSession, logger: Logger) async throws -> Int {
        let history = GratisSpeedTestHistory.load()

        if history.isFresh(at: .now), let best = history.best(at: .now) {
            logger.info("Smart Maximum: Auto uses the better of the last two tests, \(mbps(best)); no test at Play")
            return best
        }

        let test = try await runTest(userSession: userSession)
        let updated = record(test)
        let best = updated.best(at: .now) ?? test.cap

        logger.notice(
            "Smart Maximum: Auto tested at Play: \(mbps(test.cap)) (measured \(mbps(test.measured))); uses \(mbps(best)). Link \(GratisNetworkLink.name)"
        )

        return best
    }

    /// One test: 500 KB to open the connection (not timed), then 8 MB timed. The cap is 70 percent of the speed, at
    /// least 8 Mbps; `measured` is the speed itself.
    private static func runTest(userSession: UserSession) async throws -> (cap: Int, measured: Int) {
        try await fetchTestBytes(GratisSpeedTestHistory.warmUpBytes, userSession: userSession)
        try Task.checkCancellation()

        let start = ContinuousClock.now
        try await fetchTestBytes(GratisSpeedTestHistory.timedBytes, userSession: userSession)
        let seconds = max(start.duration(to: .now).seconds, 0.001)
        let measured = GratisSpeedTestHistory.measured(bytes: GratisSpeedTestHistory.timedBytes, seconds: seconds)

        return (GratisSpeedTestHistory.cap(measured: measured), measured)
    }

    /// The server's bitrate test. In a debug build with `-GratisDebugStreamBase` the test goes through the same relay
    /// as the stream, so a test on the Apple TV measures the link the stream gets.
    private static func fetchTestBytes(_ size: Int, userSession: UserSession) async throws {
        #if DEBUG
        let address = userSession.client
            .configuration
            .url
            .appendingPathComponent("Playback/BitrateTest")
            .appending(queryItems: [URLQueryItem(name: "size", value: String(size))])
        if let relayed = GratisStreamCheck.relayed(address) {
            _ = try await userSession.client.data(for: Request<Data>(url: relayed))
            return
        }
        #endif
        _ = try await userSession.send(Paths.getBitrateTestBytes(size: size))
    }

    @discardableResult
    private static func record(_ test: (cap: Int, measured: Int)) -> GratisSpeedTestHistory {
        var history = GratisSpeedTestHistory.load()
        history.add(test.cap, measured: test.measured, at: .now)
        history.save()
        return history
    }

    /// Home and a title's page call this when they appear. Nothing runs while a title is playing, or when a test
    /// under 15 minutes old exists. The test runs in the background:
    /// - with Auto chosen, so Play can start without one;
    /// - with any setting, when a Smart Maximum ceiling is live and its last stall was an hour or more ago, so the
    ///   ceiling can be lifted once the link has recovered.
    static func refreshInBackground() {
        GratisNetworkLink.start()
        handleDebugCeilingArguments()

        let isAuto = Defaults[.VideoPlayer.Playback.appMaximumBitrate] == .auto
        let recovering = GratisBitrateCeiling.recoveryDue()

        guard isAuto || recovering,
              backgroundTest == nil,
              Container.shared.mediaPlayerManager().currentSession == nil,
              !GratisSpeedTestHistory.load().isFresh(at: .now),
              let userSession = Container.shared.currentUserSession()
        else { return }

        backgroundGeneration += 1
        let generation = backgroundGeneration

        if recovering {
            Logger.swiftfin().notice(
                "Smart Maximum: background test for the ceiling \(mbps(GratisBitrateCeiling.live())), last stall over \(Int(GratisBitrateCeiling.recoveryWait / 60)) min ago"
            )
        }

        backgroundTest = Task(priority: .utility) {
            defer {
                if backgroundGeneration == generation {
                    backgroundTest = nil
                }
            }

            do {
                let test = try await runTest(userSession: userSession)
                try Task.checkCancellation()
                let history = record(test)
                let logger = Logger.swiftfin()
                logger.notice(
                    "Smart Maximum: background test measured \(mbps(test.measured)); Auto's best now \(mbps(history.best(at: .now) ?? test.cap)). Link \(GratisNetworkLink.name)"
                )
                recover(measured: test.measured, logger: logger)
            } catch {
                // Cancelled by a title starting, or the server did not answer: Play tests instead.
            }
        }
    }

    /// Lifts a live ceiling when the test shows the link has recovered.
    private static func recover(measured: Int, logger: Logger) {
        switch GratisBitrateCeiling.recover(measured: measured) {
        case .notDue:
            break

        case let .notEnough(usable, needed):
            logger.notice(
                "Smart Maximum: ceiling \(mbps(GratisBitrateCeiling.live())) kept: 70 percent of the test is \(mbps(usable)), the next step up needs over \(mbps(needed))"
            )

        case let .raised(from, to):
            logger.notice("Smart Maximum: ceiling raised from \(mbps(from)) to \(mbps(to)) after the link recovered")

        case let .cleared(from):
            logger.notice("Smart Maximum: ceiling \(mbps(from)) cleared: the link carries what was playing before the step down")
        }
    }

    /// Debug builds only, once per run, the first time home, a title's page or a resolve asks:
    /// - `-GratisDebugClearCeiling YES` removes a stored ceiling and the kept speed test results, so a test starts
    ///   clean and leaves nothing behind.
    /// - `-GratisDebugSetCeiling <bits per second>` stores a ceiling now, so a test can get a transcode at a known cap
    ///   without forcing a stall first.
    /// A step down later in the same run is kept.
    private static func handleDebugCeilingArguments() {
        #if DEBUG
        guard !debugCeilingHandled else { return }

        debugCeilingHandled = true

        let logger = Logger.swiftfin()

        if UserDefaults.standard.bool(forKey: "GratisDebugClearCeiling") {
            GratisBitrateCeiling.clear()
            UserDefaults.standard.removeObject(forKey: GratisSpeedTestHistory.storageName)
            logger.notice("Smart Maximum (debug): stored ceiling and speed test results cleared at launch")
        }

        let set = UserDefaults.standard.integer(forKey: "GratisDebugSetCeiling")
        if set > 0 {
            // With no `from`, a recovery raises this ceiling and never clears it; it still expires.
            GratisBitrateCeiling.set(set)
            logger.notice("Smart Maximum (debug): ceiling set at launch to \(mbps(GratisBitrateCeiling.live()))")
        }
        #endif
    }

    private static func cancelBackgroundTest() {
        backgroundTest?.cancel()
        backgroundTest = nil
        backgroundGeneration += 1
    }

    nonisolated static func mbps(_ bitsPerSecond: Int?) -> String {
        guard let bitsPerSecond else { return "unknown" }

        return String(format: "%.1f Mbps", Double(bitsPerSecond) / 1_000_000)
    }
}
