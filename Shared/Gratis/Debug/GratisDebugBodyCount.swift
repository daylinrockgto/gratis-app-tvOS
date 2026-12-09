//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG
import Foundation

/// Counts how often a view's `body` runs, by name.
///
/// A view calls `GratisDebugBodyCount.hit("Name")` at the top of its body. The debug
/// `status` command reports the counts under `measure.bodies`, and
/// `gratis.debug.bodiesReset` sets them back to zero. Reset, send one press, read: the
/// counts are what that one press rebuilt.
@MainActor
enum GratisDebugBodyCount {

    private(set) static var counts: [String: Int] = [:]

    static func hit(_ name: String) {
        counts[name, default: 0] += 1
    }

    /// Things that happened, each with its time, newest last. `bodiesReset` empties it. Reported as `measure.events`.
    private(set) static var events: [[Any]] = []

    static func note(_ event: String) {
        guard events.count < 600 else { return }

        events.append([Date().timeIntervalSince1970, event])
    }

    static func reset() {
        counts.removeAll()
        events.removeAll()
    }
}
#endif
