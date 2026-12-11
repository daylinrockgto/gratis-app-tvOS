//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG
import Foundation

/// Two launch switches to check how the app treats an ended sign-in and a server it cannot reach.
/// Debug builds only. A Release build has neither.
///
/// - `-GratisDebugExpireToken <user name>` replaces that user's stored token with one the server does not
///   know, once, when the user's client is first made in this run. The server is not asked to change anything.
///   The next signed-in request gets a 401 and `GratisSessionWatch` ends the sign-in.
/// - `-GratisDebugUnreachable YES` points the signed-in client at 192.0.2.1, an address kept for
///   documentation that nothing answers, so every request times out or fails as a network error.
///   With `-GratisDebugUnreachableSeconds <n>` as well, only for the first n seconds after the first signed-in
///   client is made, so Retry after that reaches the real server.
enum GratisDebugSignIn {

    private static let lock = NSLock()
    private nonisolated(unsafe) static var hasExpired = false

    /// The address nothing answers. It is in TEST-NET-1, which is never routed.
    static var unreachableURL: URL? {
        guard UserDefaults.standard.bool(forKey: "GratisDebugUnreachable") else { return nil }

        let seconds = UserDefaults.standard.double(forKey: "GratisDebugUnreachableSeconds")

        if seconds > 0, Date.now.timeIntervalSince(firstAsked) > seconds {
            return nil
        }

        return URL(string: "https://192.0.2.1")
    }

    /// When the address was first asked for in this run, close to launch.
    private static let firstAsked = Date.now

    /// Replaces the named user's stored token, the first time only. Never prints or logs any token.
    static func expireTokenIfAsked(for user: UserState) {
        guard let name = UserDefaults.standard.string(forKey: "GratisDebugExpireToken"),
              name == user.username
        else { return }

        let isFirst = lock.withLock {
            defer { hasExpired = true }
            return !hasExpired
        }

        guard isFirst else { return }

        user.accessToken = "gratis-debug-expired-\(UUID().uuidString.lowercased())"
    }
}
#endif
