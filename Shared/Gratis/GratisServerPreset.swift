//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// The server a fresh install connects to by itself.
///
/// The address is not in git. It comes from `GRATIS_SERVER_URL` in the
/// ignored `XcodeConfig/DevelopmentTeam.xcconfig` and reaches the app
/// through the `GratisServerURL` key in `Info.plist`.
enum GratisServerPreset {

    private static let key = "GratisServerURL"

    /// The preset address, or `nil` when the build has none.
    static var address: String? {
        #if DEBUG
        // Lets a debug launch test another address, for example an unreachable one:
        // `xcrun simctl launch booted <bundle id> -GratisServerURL <address>`
        if let override = clean(UserDefaults.standard.string(forKey: key)) {
            return override
        }
        #endif

        return clean(Bundle.main.object(forInfoDictionaryKey: key) as? String)
    }

    private static func clean(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty
        else { return nil }

        return value
    }
}
