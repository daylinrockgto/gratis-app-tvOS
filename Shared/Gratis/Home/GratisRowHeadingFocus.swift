//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension EnvironmentValues {

    /// Whether a row's heading can take focus. It is true everywhere except the
    /// Gratis home page on Apple TV, which switches headings off until a card has
    /// focus, so that focus arriving on the page lands on a card.
    @Entry
    var gratisRowHeadingsTakeFocus: Bool = true

    /// The id of the home page row a card is in. Set for every row. On Apple TV the
    /// home page uses it to tell apart two cards of one title in two rows.
    @Entry
    var gratisHomeRowID: String?
}
