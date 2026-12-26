//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import CollectionHStack
import SwiftUI

extension EnvironmentValues {

    /// Set on the Gratis home page.
    ///
    /// On Apple TV its rows then sit in the row package's focus scope and each row takes focus back on the
    /// card it left. See `gratisFocusReturn`. On iPhone and iPad its cards have the marks and labels of the
    /// Android TV app's cards. See GratisPhoneCards.swift.
    @Entry
    var gratisHomeRows: Bool = false
}

#if os(tvOS)
@MainActor
extension CollectionHStack {

    /// Focus that comes back into a home row lands on the card it left, not on the card nearest the one it came from.
    ///
    /// tvOS picks the nearest card each time focus enters a row. In a row that has been scrolled that is often
    /// the card before the one focus left. The row keeps the card it last had focus on and takes focus there.
    /// It works only inside `CollectionHStackFocusScope`, which `ContentGroupView` puts around the home page.
    /// Rows anywhere but the home page are left as they are.
    func gratisFocusReturn(isHome: Bool, row: String?) -> Self {
        guard isHome, row != nil else { return self }

        return focusBehavior(initial: .automatic, returning: .lastFocused)
    }
}
#endif
