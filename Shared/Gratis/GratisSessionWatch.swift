//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import FactoryKit
import Foundation
import Get
import JellyfinAPI

/// Watches every request one signed-in user's client sends, and ends that user's sign-in when the server has.
///
/// A 401 answer to a signed-in request means the server no longer takes the user's token, for example because
/// the session was signed out on the server or the token was revoked. Upstream showed the raw error on whatever
/// page asked, and the viewer had to find the Sign In button. Now the first 401 stops every later request for
/// that user and signs the user out with `authenticationExpired`, which opens the app's own sign-in screen for
/// that user with one plain line saying the sign-in has expired. Every other user's sign-in is kept.
///
/// Timeouts, network errors and server errors (5xx) never sign anyone out. Their pages show a line asking to
/// try again, from `GratisErrorText`, and the sign-in is kept.
final class GratisSessionWatch: APIClientDelegate, @unchecked Sendable {

    /// The error every request gets once the user's sign-in has ended, instead of being sent.
    struct Ended: LocalizedError {

        var errorDescription: String? {
            L10n.gratisSignInExpired
        }
    }

    private let userID: String
    private let lock = NSLock()
    private var hasEnded = false

    init(userID: String) {
        self.userID = userID
    }

    func client(_ client: APIClient, willSendRequest request: inout URLRequest) async throws {
        // No further calls for a user whose sign-in has ended.
        if lock.withLock({ hasEnded }) {
            throw Ended()
        }
    }

    func client(_ client: APIClient, validateResponse response: HTTPURLResponse, data: Data, task: URLSessionTask) throws {
        guard (200 ..< 300).contains(response.statusCode) else {
            if response.statusCode == 401 {
                ended()
            }

            throw APIError.unacceptableStatusCode(response.statusCode)
        }
    }

    private func ended() {
        let isFirst = lock.withLock {
            defer { hasEnded = true }
            return !hasEnded
        }

        guard isFirst else { return }

        let userID = userID

        Task { @MainActor in
            let manager = Container.shared.userSessionManager()

            // Only the user whose request was refused, and only while that user is the one signed in.
            guard manager.currentSession?.user.id == userID else { return }

            await manager.signOut(reason: .authenticationExpired)
        }
    }
}

/// The line a page shows for an error. Plain words for the errors a viewer meets, the error's own text otherwise.
enum GratisErrorText {

    static func line(for error: Error) -> String {
        if error is GratisSessionWatch.Ended {
            return L10n.gratisSignInExpired
        }

        if let apiError = error as? APIError, case let .unacceptableStatusCode(code) = apiError {
            if code == 401 {
                return L10n.gratisSignInExpired
            }
            if (500 ..< 600).contains(code) {
                return L10n.gratisServerError
            }
        }

        if (error as NSError).domain == NSURLErrorDomain {
            return L10n.gratisServerUnreachable
        }

        return error.localizedDescription
    }
}
