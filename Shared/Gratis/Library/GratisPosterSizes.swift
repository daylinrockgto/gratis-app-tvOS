//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// The picture width a card asks the server for, where upstream's own answer is much larger than the card.
///
/// Upstream asks for 500 points of picture for every small card on tvOS. A portrait card in a library grid is
/// drawn 254 points wide, so it was handed a picture with about four times the pixels it can show, and every
/// one of them is decoded and kept in memory while the grid scrolls. The width here covers the card when it is
/// focused and lifted. The request is the width times the screen scale, as before.
enum GratisPosterSizes {

    /// Portrait and square cards in a library grid on tvOS: 254 points wide at rest, about 287 when focused.
    static let libraryGridPortraitWidth: CGFloat = 290

    static func libraryGrid(_ displayType: PosterDisplayType) -> PosterDisplayType.Size {
        #if os(tvOS)
        switch displayType {
        case .portrait, .square:
            .custom(width: libraryGridPortraitWidth)
        case .landscape:
            .small
        }
        #else
        .small
        #endif
    }
}
