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

    /// Limits how many rows of a page are drawn. `nil` everywhere except the Gratis home
    /// page on Apple TV.
    @Entry
    var gratisRowStaging: GratisRowStaging?
}

/// How many rows of a page are drawn, counted from the top. `nil` is all of them. The
/// Gratis home page on Apple TV sets a limit from when it shows until a card has had
/// focus and the rows below have been added. With no card in focus the rows are added
/// four seconds after they arrive.
///
/// The limit is held in an object so that a change to it redraws only the stack of
/// rows. A plain value in the environment would make every view that reads the whole
/// environment, such as each card's picture, run again on every step.
@Observable
final class GratisRowStaging {

    var limit: Int?

    /// How many rows the page's stack of rows has, drawn or not. The stack of rows writes it. A preference
    /// cannot carry it, because the rows sit in a focus scope of their own and a preference stops there.
    var rows = 0

    init(limit: Int?) {
        self.limit = limit
    }
}

/// How many rows a page's stack of rows has, drawn or not. Zero while the page has
/// no rows, as when it is loading. The Gratis home page on Apple TV reads it to know
/// when its rows are on the page and how many there are to add.
struct GratisRowCountKey: PreferenceKey {

    static let defaultValue = 0

    static func reduce(value: inout Int, nextValue: () -> Int) {
        value = max(value, nextValue())
    }
}
