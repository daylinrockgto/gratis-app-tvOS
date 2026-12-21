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
///
/// Release builds, which are the TestFlight builds, keep no network request or response bodies. Debug builds
/// keep them, up to the store's own 8 MB a body.
enum GratisLogLimits {

    static let maxAge: TimeInterval = 7 * 86400
    static let sizeLimit: Int64 = 20 * 1_000_000

    /// Call at launch, before anything opens the log store. Reading `LoggerStore.shared` opens it.
    static func apply() {
        removeFolderIfOverLimit()

        let store = LoggerStore.shared

        store.configuration.maxAge = maxAge
        store.configuration.sizeLimit = sizeLimit

        #if !DEBUG
        // The store keeps a body only when it is smaller than this, so 0 keeps none. The same limit applies to
        // request bodies. Each request is still logged: its address, status, headers and timings.
        store.configuration.responseBodySizeLimit = 0
        #endif

        GratisLogPrivacy.apply()
    }

    /// The store's folder, as Pulse makes it: `Library/Caches/Logs/com.github.kean.logger` on Apple TV and
    /// `Library/Logs/com.github.kean.logger` on iPhone and iPad.
    private static var folder: URL? {
        #if os(tvOS)
        let directory = FileManager.SearchPathDirectory.cachesDirectory
        #else
        let directory = FileManager.SearchPathDirectory.libraryDirectory
        #endif

        return FileManager.default
            .urls(for: directory, in: .userDomainMask)
            .first?
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("com.github.kean.logger", isDirectory: true)
    }

    /// A store already over the limit, such as the 229 MB one from before the limit, is removed whole before it
    /// opens. The store's own sweep removes only part of it at a time. Pulse makes a new empty store.
    private static func removeFolderIfOverLimit() {
        guard let folder, let size = size(of: folder), size > sizeLimit else { return }

        try? FileManager.default.removeItem(at: folder)
    }

    private static func size(of folder: URL) -> Int64? {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]

        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else {
            return nil
        }

        var total: Int64 = 0

        for case let file as URL in files {
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else {
                continue
            }

            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }

        return total
    }
}
