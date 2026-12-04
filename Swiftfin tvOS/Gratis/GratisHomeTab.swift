//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension TabItem {

    /// The Gratis home page on Apple TV.
    static var gratisHome: TabItem {
        let provider = GratisHomeContentGroupProvider()

        return TabItem(
            id: provider.id,
            title: provider.displayTitle,
            systemImage: "house.fill"
        ) {
            GratisHomePage(provider: provider)
        }
    }
}

/// The home page on plain ink, with focus arriving on a card.
///
/// The background is ink. No blurred picture is drawn behind the rows.
///
/// Focus that arrives on the page lands on a card, never on a row heading. A
/// heading is a button, and tvOS picks the first row's heading when the page
/// shows after a slow start and there is no banner. So headings cannot take
/// focus until a card has it. From then on they can, and the remote reaches a
/// heading by going up from its row. When focus leaves the page they are
/// switched off again, so coming back lands on a card too.
///
/// A page opened from this one is the exception. Headings stay on while it covers
/// the home page, so Back gives focus to the heading or the card it came from.
/// With headings off, Back from a row's own page put focus on a card of the row above.
private struct GratisHomePage: View {

    @EnvironmentObject
    private var coordinator: NavigationCoordinator

    @FocusedValue(\.focusedPoster)
    private var focusedPoster

    @FocusState
    private var isFocusInside: Bool

    @ObservedObject
    private var trailer = GratisBannerTrailer.shared

    @State
    private var headingsTakeFocus = false

    let provider: GratisHomeContentGroupProvider

    /// A row card or a banner card has focus.
    private var isFocusOnCard: Bool {
        focusedPoster != nil || trailer.selectedID != nil
    }

    /// A card, a heading or the loading spinner has focus.
    private var isFocusOnPage: Bool {
        isFocusOnCard || isFocusInside
    }

    /// A page or the player opened from this page is up. On Apple TV those are presented over it.
    private var isCovered: Bool {
        coordinator.presentedSheet != nil || coordinator.presentedFullScreen != nil || !coordinator.path.isEmpty
    }

    @ContentBuilder
    var body: some View {
        ContentGroupView(provider: provider)
            .environment(\.gratisRowHeadingsTakeFocus, headingsTakeFocus)
            .environment(\.gratisHomeFocusReturn, GratisHomeFocusReturn.shared)
            .focused($isFocusInside)
            .background {
                Color.gratisInk
                    .ignoresSafeArea()
            }
            .onChange(of: isFocusOnCard, initial: true) { _, onCard in
                guard onCard, !headingsTakeFocus else { return }

                headingsTakeFocus = true
                GratisHomeStore.shared.noteFocus("a card has focus, headings can take focus")
            }
            .onChange(of: isFocusOnPage) { _, onPage in
                guard !onPage, headingsTakeFocus else { return }

                // Focus went to a page opened from this one, not to the tabs.
                guard !isCovered else {
                    GratisHomeStore.shared.noteFocus("focus is on a page opened from here, headings stay on")
                    return
                }

                headingsTakeFocus = false
                GratisHomeStore.shared.noteFocus("focus is off the page, headings cannot take focus")
            }
            .onChange(of: isCovered) { _, isCovered in
                // Back from a film or a title's page gives focus to the card it was opened from.
                if isCovered {
                    GratisHomeFocusReturn.shared.pageWasCovered()
                } else {
                    GratisHomeFocusReturn.shared.pageWasUncovered()
                }
            }
            .onDisappear {
                GratisHomeFocusReturn.shared.pageWentAway()
            }
    }
}
