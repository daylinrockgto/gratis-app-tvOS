//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Pulse

/// How much log the app keeps.
///
/// The app's log store keeps 256 MB and two weeks by default. On the Apple TV that was 1735 files and 229 MB in
/// `Library/Caches/Logs` (2026-12-10). Now it keeps at most 7 days and about 20 MB. The store removes what is
/// older or over the size when it sweeps, which it does about 10 s after launch when its last sweep was more
/// than an hour ago.
enum GratisLogLimits {

    static let maxAge: TimeInterval = 7 * 86400
    static let sizeLimit: Int64 = 20 * 1_000_000

    /// Call at launch, before anything is logged.
    static func apply() {
        let store = LoggerStore.shared

        store.configuration.maxAge = maxAge
        store.configuration.sizeLimit = sizeLimit
    }
}
