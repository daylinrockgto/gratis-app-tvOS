//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

extension View {

    /// The home page's duties that do not depend on how its rows are drawn. The SwiftUI page and the UIKit page
    /// both use this, so a page that draws its rows another way still runs every one of them.
    ///
    /// - Parameters:
    ///   - staging: the object that holds the page's rows. Focus return reads the rows from it.
    ///   - isFocusOnCard: a row card or a banner card has focus.
    ///   - isFocusOnPage: a card, a heading or the loading spinner has focus.
    ///   - headingsTakeFocus: whether row headings can take focus. See `GratisHomePageDuties`.
    @ContentBuilder
    func gratisHomePageDuties(
        staging: GratisRowStaging,
        isFocusOnCard: Bool,
        isFocusOnPage: Bool,
        headingsTakeFocus: Binding<Bool>
    ) -> some View {
        modifier(
            GratisHomePageDuties(
                staging: staging,
                isFocusOnCard: isFocusOnCard,
                isFocusOnPage: isFocusOnPage,
                headingsTakeFocus: headingsTakeFocus
            )
        )
    }
}

/// What the home page does besides drawing its rows:
///
/// - The background is ink. No blurred picture is drawn behind the rows.
/// - With Auto chosen, its speed test runs when the page shows rather than at Play, and a ceiling that stepped
///   down is tested again for recovery. See `GratisQualityCap`. A page that skipped this would keep a stepped
///   down ceiling for twelve hours.
/// - Focus return: the page hands its rows to `GratisHomeFocusReturn`, and tells it when a page or the player
///   covers the home page, when it is uncovered and when the home page goes away. Back from a film or a title's
///   page then gives focus to the card it was opened from, or the card now in its place.
/// - The heading rule. Focus that arrives on the page lands on a card, never on a row heading. So headings
///   cannot take focus until a card has it. From then on they can, and the remote reaches a heading by going
///   up from its row. When focus leaves the page they are switched off again, so coming back lands on a card
///   too. A page opened from this one is the exception: headings stay on while it covers the home page, so
///   Back gives focus to the heading or the card it came from.
struct GratisHomePageDuties: ViewModifier {

    @EnvironmentObject
    private var coordinator: NavigationCoordinator

    let staging: GratisRowStaging
    let isFocusOnCard: Bool
    let isFocusOnPage: Bool

    @Binding
    var headingsTakeFocus: Bool

    /// A page or the player opened from this page is up. On Apple TV those are presented over it.
    private var isCovered: Bool {
        coordinator.presentedSheet != nil || coordinator.presentedFullScreen != nil || !coordinator.path.isEmpty
    }

    @ContentBuilder
    func body(content: Content) -> some View {
        content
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
            .onAppear {
                // Focus coming back to a card that left its row goes to the card now in its place.
                GratisHomeFocusReturn.shared.attach(staging)
                // With Auto chosen, its speed test runs here rather than at Play. See GratisQualityCap.swift.
                GratisQualityCap.refreshInBackground()
            }
            .onDisappear {
                GratisHomeFocusReturn.shared.pageWentAway()
            }
    }
}
