//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Get

/// Plain words for the sign in error a person causes most. Upstream shows the network layer's own text, so a
/// wrong password read "Response status code was unacceptable: 401."
enum GratisSignInError: LocalizedError {

    case wrongUsernameOrPassword

    var errorDescription: String? {
        switch self {
        case .wrongUsernameOrPassword:
            L10n.gratisWrongUsernameOrPassword
        }
    }

    /// Runs a user name and password sign in and gives a 401 from it as `wrongUsernameOrPassword`.
    /// Every other error passes through unchanged.
    static func clearing<T>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch let APIError.unacceptableStatusCode(code) where code == 401 {
            throw GratisSignInError.wrongUsernameOrPassword
        }
    }
}
