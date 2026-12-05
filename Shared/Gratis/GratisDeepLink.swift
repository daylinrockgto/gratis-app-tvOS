//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// Lets a link that starts with the app's own URL scheme reach upstream's deep link reader.
///
/// Upstream reads links that start with its own two schemes. Gratis registers `gratis` only,
/// so without this a link opens the app and then nothing.
enum GratisDeepLink {

    /// The link as text, with the Gratis scheme swapped for upstream's on iPhone and iPad.
    /// Apple TV gets the link unchanged.
    static func upstreamForm(of url: URL) -> String {
        #if os(iOS)
        guard url.scheme?.lowercased() == GratisBrand.urlScheme else { return url.absoluteString }

        return "swiftfin" + String(url.absoluteString.dropFirst(GratisBrand.urlScheme.count))
        #else
        return url.absoluteString
        #endif
    }
}
