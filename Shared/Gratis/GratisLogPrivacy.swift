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
/// their place. `GratisRedactingLogHandler` does the same for the app's own log lines. This holds in every build.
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

    /// `api_key` and `ApiKey`. Pulse lowercases a query item's name before it looks in this set, so `ApiKey`, which
    /// the server socket's address uses, is listed as `apikey`.
    static let sensitiveQueryItems: Set<String> = ["api_key", "apikey"]

    static let sensitiveDataFields: Set<String> = ["AccessToken"]

    static func redact(_ configuration: inout NetworkLogger.Configuration) {
        configuration.sensitiveHeaders = sensitiveHeaders
        configuration.sensitiveQueryItems = sensitiveQueryItems
        configuration.sensitiveDataFields = sensitiveDataFields
    }

    /// Where a token can sit in a line of text: after `api_key=` or `ApiKey=` in an address (also percent encoded),
    /// after `Token="` in an authorization header, after an `X-Emby-Token` or `X-MediaBrowser-Token` header name,
    /// and in an `AccessToken` field. The first group is kept and the token after it becomes `<private>`.
    private static let tokenPatterns: [NSRegularExpression] = [
        #"(?i)(api_?key(?:=|%3D))[0-9A-Za-z\-]+"#,
        #"(Token=\\?")[^"\\]+"#,
        #"(?i)(x-(?:emby|mediabrowser)-token\\?"?\s*[:=]\s*\\?"?)[^",\s\\]+"#,
        #"("AccessToken\\?"\s*:\s*\\?")[^"\\]+"#,
    ]
        .compactMap { try? NSRegularExpression(pattern: $0) }

    /// A quick test before the patterns run, so most log lines cost one search.
    static func mayHoldToken(_ text: String) -> Bool {
        text.range(of: "key", options: .caseInsensitive) != nil || text.range(of: "token", options: .caseInsensitive) != nil
    }

    /// Replaces any token in `text` with `<private>`.
    static func redact(_ text: String) -> String {
        guard mayHoldToken(text) else { return text }

        return tokenPatterns.reduce(text) { text, pattern in
            pattern.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: "$1<private>"
            )
        }
    }

    /// Called at launch by `GratisLogLimits.apply()`, before the Logs screen can open.
    static func apply() {
        #if !DEBUG
        UserSettings.shared.isRemoteLoggingHidden = true
        #endif
    }
}
