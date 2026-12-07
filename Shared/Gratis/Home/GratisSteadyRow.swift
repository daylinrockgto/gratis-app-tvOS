//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// What a row of cards is made from. While this is the same, the row's cards do not need building again.
struct GratisRowKey: Equatable {

    let ids: [AnyHashable]
    let displayType: PosterDisplayType
    let size: PosterDisplayType.Size

    init(_ elements: some Collection<some Poster>, _ displayType: PosterDisplayType, _ size: PosterDisplayType.Size) {
        self.ids = elements.map { AnyHashable($0.id) }
        self.displayType = displayType
        self.size = size
    }
}

/// Keeps a row's cards as they are when the row's own body runs again for a reason that does not change them.
///
/// A row on the home page holds a focus state, which changes each time focus enters or leaves the row. That
/// runs the row's body again, the body hands the collection of cards a new copy of the same list, and the
/// collection sets up every card on screen again. One Up or Down press cost 8 to 16 cards built again, and
/// holding Down kept the main thread busy three quarters of the time in the Simulator on a Mac.
///
/// SwiftUI skips this view's body while the key is equal. A card still follows its own film, because each
/// card watches the shared copy of its item.
struct GratisSteadyRow<Content: View>: View, Equatable {

    let key: GratisRowKey
    @ContentBuilder
    let content: () -> Content

    nonisolated static func == (lhs: GratisSteadyRow<Content>, rhs: GratisSteadyRow<Content>) -> Bool {
        lhs.key == rhs.key
    }

    @ContentBuilder
    var body: some View {
        content()
    }
}
