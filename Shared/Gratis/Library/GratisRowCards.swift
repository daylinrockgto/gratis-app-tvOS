//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

// Gratis: a row of cards counts as unchanged while its items, poster type and size are the same.
//
// A home row section keeps focus state for its heading and its cards, so focus moving into or out
// of a row runs the section again. Without this the row was handed to the collection view again on
// every such press, and the collection view built every visible card again. With `.equatable()` on
// the row the cards are built again only when the row's items change, and each card follows its own
// focus as before.
//
// The select action is left out of the comparison. It is made from the section's router and the
// item, which do not change while the section is on screen.
extension PosterHStack: Equatable where Data: Equatable {

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.displayType == rhs.displayType && lhs.size == rhs.size && lhs.elements == rhs.elements
    }
}
