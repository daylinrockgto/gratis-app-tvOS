//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import CollectionHStack
import SwiftUI

/// A home row that is built again comes back at the card focus left it on, as Netflix does.
///
/// `GratisRowWindow` swaps rows far from the screen for empty space, and a row built again would start at
/// its first card. Each card tells the window when it takes focus, and the window keeps that card's id for
/// the row. When the row is built again it is scrolled, with no animation, so that card is its leading card.
/// A card that has left the row since is not found and the row starts at its first card.
struct GratisRowPosition: ViewModifier {

    @Environment(\.gratisRowWindow)
    private var window
    @Environment(\.gratisHomeRowID)
    private var rowID

    let proxy: CollectionHStackProxy

    @ContentBuilder
    func body(content: Content) -> some View {
        if let window, let rowID {
            content
                .task {
                    guard let card = window.card(in: rowID) else { return }

                    GratisHomeStore.shared.noteFocus("row \(rowID) is built again and goes to the card focus left it on")

                    // The row has no width on its first pass, so there is nowhere to scroll to yet.
                    for _ in 0 ..< 3 {
                        proxy.scrollTo(id: card, animated: false)
                        try? await Task.sleep(for: .milliseconds(60))
                    }
                }
        } else {
            content
        }
    }
}
