//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI

/// The first call home makes to the server, with a short wait.
///
/// When the server could not be reached, home waited on its own calls: up to 20 s for the Gratis rows, then
/// about 20 s more for the stock rows, so the retry line showed about 41 s after launch (Apple TV,
/// 2026-12-10). Now home first asks for the server's public info and gives it 8 s. If that fails, home shows
/// the retry line at once, before any other call is made. Every other call keeps its normal timeout, so a slow
/// page is never taken for a server that is down.
///
/// The check runs until it passes once for a signed-in session, and again after any failure. Retry on the
/// error page, and the app coming back to the front while that page shows, run it again.
@MainActor
enum GratisServerCheck {

    /// How long the check waits for the server.
    static let wait: TimeInterval = 8

    /// The session the check last passed for. A new sign-in is a new session and is checked again.
    private weak static var passed: UserSession?

    #if DEBUG
    private(set) static var lastSeconds: TimeInterval?
    private(set) static var lastFailure: String?
    #endif

    /// Returns at once for a session that has passed. Otherwise asks the server and throws when it does not
    /// answer within `wait`, or answers with an error.
    static func ensureReachable(_ userSession: UserSession) async throws {
        guard passed !== userSession else { return }

        let start = Date.now

        do {
            try await check(client: userSession.client)
            passed = userSession

            #if DEBUG
            lastSeconds = Date.now.timeIntervalSince(start)
            lastFailure = nil
            #endif
        } catch {
            #if DEBUG
            lastSeconds = Date.now.timeIntervalSince(start)
            lastFailure = "\(type(of: error))"
            #endif

            throw error
        }
    }

    private static func check(client: JellyfinClient) async throws {
        let wait = wait

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                _ = try await client.send(Paths.getPublicSystemInfo) { request in
                    request.timeoutInterval = wait
                }
            }

            // The request's own timeout should end it first. This ends the wait if it does not.
            group.addTask {
                try await Task.sleep(for: .seconds(wait + 0.5))
                throw URLError(.timedOut)
            }

            try await group.next()
            group.cancelAll()
        }
    }
}
