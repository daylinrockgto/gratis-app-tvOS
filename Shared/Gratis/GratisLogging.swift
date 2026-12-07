//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// What the app writes to its own log store, the one shown on the Logs screen in settings.
enum GratisLogging {

    /// Upstream records every picture it downloads in the log store: the request, the reply and the whole
    /// picture, written to disk while the page that asked for it is scrolling. On a first browse of a library
    /// that is one write per poster. Pictures are left out. Requests to the server's API are still recorded.
    static let recordsPictures = false
}
