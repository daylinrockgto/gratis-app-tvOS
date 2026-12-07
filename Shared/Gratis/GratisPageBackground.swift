//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if os(tvOS)
import SwiftUI

extension FocusedValues {

    /// True while focus is in a page that draws its own plain background.
    @Entry
    var gratisPlainBackground: Bool?
}

/// The blurred picture behind a library page on Apple TV, which follows the card with focus.
///
/// Upstream asks the server for that picture with no size, so it gets the backdrop as it was stored. Each time
/// focus rested on a card for half a second a picture of up to 3840 by 2160 pixels was downloaded and decoded,
/// about 33 MB in memory, to be drawn under a blur that hides every detail in it. Upstream also does this behind
/// every tab, and the home page covers it with ink, so there the picture was loaded and never seen.
enum GratisPageBackground {

    /// The width asked for, in points. The request is this times the screen scale, 640 pixels on a 4K screen.
    static let pictureWidth: CGFloat = 320

    /// The card whose picture goes behind the page. None while focus is in a page with its own background.
    static func poster(_ focused: AnyPoster?, plain: Bool?) -> AnyPoster? {
        plain == true ? nil : focused
    }

    static var environment: AnyPoster.Environment {
        .init(maxWidth: pictureWidth, quality: 90, viewContext: .isBackdrop)
    }
}
#endif
