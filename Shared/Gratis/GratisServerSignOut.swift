//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import FactoryKit
import Foundation
import JellyfinAPI
import Logging
import Pulse

/// Ends a stored user's session on the server when the user is deleted from this device.
///
/// Upstream removes the user from the app and leaves its access token valid on the
/// server and stored in the keychain. Gratis asks the server to end that session, so
/// the token stops working, and removes the token from the keychain.
///
/// The request is best effort. With no network the user is still removed from this
/// device, and the session stays on the server until it is removed there.
///
/// Switch user in settings does not come through here. It keeps the user and the
/// token so that the user can be picked again without signing in.
enum GratisServerSignOut {

    private static let logger = Logger.swiftfin()

    /// Call before the user's stored data is deleted.
    static func endSession(of user: UserState) {
        let keychain = Container.shared.keychainService()
        let tokenKey = "\(user.id)-accessToken"

        guard let token = keychain.get(tokenKey), !token.isEmpty else { return }

        keychain.delete(tokenKey)

        guard let server = StoredValues[.Server.servers].first(where: { $0.id == user.serverID }) else {
            logger.warning("Gratis: no stored server for the deleted user, its session was not ended on the server")
            return
        }

        let client = JellyfinClient(
            configuration: .swiftfinConfiguration(url: server.effectiveServerURL, accessToken: token),
            sessionConfiguration: .swiftfin,
            sessionDelegate: URLSessionProxyDelegate(logger: NetworkLogger.swiftfin())
        )

        Task {
            do {
                try await client.signOut()
                logger.info("Gratis: the server ended the deleted user's session")
            } catch {
                logger.warning("Gratis: the server did not end the deleted user's session")
            }
        }
    }
}
