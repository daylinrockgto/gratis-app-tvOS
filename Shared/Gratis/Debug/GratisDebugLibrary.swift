//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import FactoryKit
import Foundation

/// `gratis.debug.libraryChanged` makes the signed in session's item store announce a library change, the same call a
/// `LibraryChanged` message from the server makes when a scan finds new or changed files. A test can then see what a
/// scan does to an open grid without changing anything on the server.
@MainActor
enum GratisDebugLibrary {

    static let commands = ["libraryChanged"]

    static func handle(_ command: String) {
        guard command == "libraryChanged" else { return }

        Container.shared.currentUserSession()?.items.libraryDidChange()
    }
}
#endif
