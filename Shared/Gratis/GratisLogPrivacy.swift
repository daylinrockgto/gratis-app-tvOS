//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Pulse
import PulseUI

/// Keeps the signed-in user's secrets out of the app's log, and the log on the device.
///
/// The network logger writes every request's address and headers to the log store, which the Logs screen shows.
/// A Jellyfin request carries the user's access token in a header or in the address, so the store held it. Now
/// the logger replaces these before anything is stored: the four headers Jellyfin reads a token from, the two
/// query items it reads one from, and the `AccessToken` field of a sign-in answer. Pulse writes `<private>` in
/// their place. This holds in every build.
///
/// Release builds also hide the Logs screen's Remote Logging section, which would offer to send the log to a Mac
/// found on the local network.
enum GratisLogPrivacy {

    static let sensitiveHeaders: Set<String> = [
        "Authorization",
        "X-Emby-Authorization",
        "X-Emby-Token",
        "X-MediaBrowser-Token",
    ]

    static let sensitiveQueryItems: Set<String> = ["api_key", "ApiKey"]

    static let sensitiveDataFields: Set<String> = ["AccessToken"]

    static func redact(_ configuration: inout NetworkLogger.Configuration) {
        configuration.sensitiveHeaders = sensitiveHeaders
        configuration.sensitiveQueryItems = sensitiveQueryItems
        configuration.sensitiveDataFields = sensitiveDataFields
    }

    /// Called at launch by `GratisLogLimits.apply()`, before the Logs screen can open.
    static func apply() {
        #if !DEBUG
        UserSettings.shared.isRemoteLoggingHidden = true
        #endif
    }
}
