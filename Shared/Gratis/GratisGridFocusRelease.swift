//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if os(tvOS)
import SwiftUI

/// Ends a library grid's wait for its first card as soon as any card has focus.
///
/// Upstream's grid starts its `FocusCoordinator` waiting for the first card, and keeps the filter column
/// disabled until that card has had focus. Coming down from the tab bar, the focus engine lands on the card
/// under the tab, which for Movies is the third card, so the wait never ended: Right could not reach the
/// filter column until focus had been taken back to the first card. Here any other card that gets focus
/// ends the wait too. The first card keeps upstream's own modifier.
struct GratisGridFocusRelease: ViewModifier {

    @FocusState
    private var isFocused: Bool

    let coordinator: FocusCoordinator

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .onChange(of: isFocused) { _, isFocused in
                guard isFocused, coordinator.isInitialFocusPending else { return }

                coordinator.resolveInitialFocus()
            }
    }
}

extension View {

    @ContentBuilder
    func gratisReleasesInitialFocus(_ coordinator: FocusCoordinator) -> some View {
        modifier(GratisGridFocusRelease(coordinator: coordinator))
    }
}
#endif
