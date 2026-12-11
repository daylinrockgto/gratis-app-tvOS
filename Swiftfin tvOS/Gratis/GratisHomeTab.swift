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
/// The top rows are drawn first. With every row drawn at once, a card on an Apple TV 4K
/// (2nd generation) first had focus about three seconds after the rows were handed to
/// the page, and nothing responded before that. Reading the code, the page builds every
/// row in one pass on the main thread. So the page shows with its first three rows, and
/// once a card has focus the others are added one at a time with a pause after each.
/// They are below the screen then. Adding waits while a page or the player covers this
/// page. Only the first draw of the page is staged. If no card takes focus, the others
/// are added four seconds after the rows arrive.
///
/// A page opened from this one is the exception. Headings stay on while it covers
/// the home page, so Back gives focus to the heading or the card it came from.
/// With headings off, Back from a row's own page put focus on a card of the row above.
private struct GratisHomePage: View {

    @EnvironmentObject
    private var coordinator: NavigationCoordinator

    /// Whether a row card has focus, from `GratisPosterFocusReader`. Changes only when that answer changes.
    @State
    private var isPosterFocused = false

    @FocusState
    private var isFocusInside: Bool

    @ObservedObject
    private var trailer = GratisBannerTrailer.shared

    @State
    private var headingsTakeFocus = false

    /// Holds how many rows are drawn. `nil` is all of them.
    @State
    private var staging = GratisRowStaging(limit: GratisHomePage.firstRows)

    @State
    private var isDrawingTheRest = false

    /// How many rows the page has, drawn or not. Zero until the rows are on the page.
    @State
    private var rowsOnPage = 0

    /// How many rows are drawn with the page. With a banner and something to continue
    /// that is the banner, Continue Watching and Next Up. Otherwise it is the first
    /// three rows that have cards.
    private static var firstRows: Int {
        #if DEBUG
        if let count = GratisHomeDebugSwitches.firstRows {
            return count
        }
        #endif

        return 3
    }

    /// How long the page waits for a card to take focus before it adds the other rows anyway.
    private static let longestWaitForFocus: Duration = .seconds(4)

    let provider: GratisHomeContentGroupProvider

    /// A row card or a banner card has focus.
    private var isFocusOnCard: Bool {
        isPosterFocused || trailer.selectedID != nil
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
            .environment(\.gratisRowStaging, staging)
            .environment(\.gratisHomeRows, true)
            .focused($isFocusInside)
            .background {
                Color.gratisInk
                    .ignoresSafeArea()
            }
            .background {
                GratisPosterFocusReader(isPosterFocused: $isPosterFocused)
            }
            .onChange(of: isFocusOnCard, initial: true) { _, onCard in
                guard onCard, !headingsTakeFocus else { return }

                headingsTakeFocus = true
                GratisHomeStore.shared.noteFocus("a card has focus, headings can take focus")
            }
            .onChange(of: isFocusOnCard, initial: true) { _, onCard in
                guard onCard else { return }

                drawTheRest()
            }
            // The rows sit in a focus scope, which a preference does not cross. See `gratisFocusReturn`.
            .onChange(of: staging.rows, initial: true) { _, count in
                rowsOnPage = count
            }
            .onChange(of: rowsOnPage) {
                // A card had focus before the rows were here.
                guard isFocusOnCard else { return }

                drawTheRest()
            }
            .task(id: rowsOnPage > 0) {
                // No card took focus, for example because the viewer went up to the
                // tabs while the rows were loading. The other rows are added anyway.
                guard rowsOnPage > 0 else { return }

                try? await Task.sleep(for: Self.longestWaitForFocus)

                guard !Task.isCancelled else { return }

                drawTheRest(because: "no card took focus")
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

    /// Adds the rows below the first ones, one at a time. Runs once, when a card first
    /// has focus and the rows are on the page, or four seconds after the rows arrive if
    /// no card has.
    ///
    /// Each row is built on the main thread. So while a title's page or the player covers
    /// this page nothing is added, and the adding carries on when this page is back.
    private func drawTheRest(because reason: String = "a card has focus") {
        guard staging.limit != nil, !isDrawingTheRest, rowsOnPage > 0 else { return }

        isDrawingTheRest = true
        GratisHomeStore.shared.noteFocus("\(reason), the rows below are being added")

        Task { @MainActor in
            var count = Self.firstRows

            // The focus animation of the card that took focus runs first.
            try? await Task.sleep(for: .milliseconds(100))

            while count < rowsOnPage {
                while isCovered {
                    try? await Task.sleep(for: .milliseconds(250))
                }

                count += 1
                staging.limit = count

                // The first wait cannot end before the new row is drawn, because drawing
                // holds the main thread. The second is then time with the main thread
                // free, for a press or the focus animation.
                try? await Task.sleep(for: .milliseconds(60))
                try? await Task.sleep(for: .milliseconds(40))
            }

            staging.limit = nil
            GratisHomeStore.shared.noteFocus("every row is drawn")
        }
    }
}

/// Tells the home page whether a row card has focus, and only when that answer changes.
///
/// The focused card is a focused value that changes on every step of a held Down. Read on the page itself, each
/// step made SwiftUI evaluate the whole page again, the rows' container included, although the page only needs to
/// know whether some card has focus. Here the value is read by an empty view behind the page, and the page's state
/// changes only when focus moves onto the cards or off them.
private struct GratisPosterFocusReader: View {

    @FocusedValue(\.focusedPoster)
    private var focusedPoster

    @Binding
    var isPosterFocused: Bool

    @ContentBuilder
    var body: some View {
        Color.clear
            .onChange(of: focusedPoster != nil, initial: true) { _, isFocused in
                guard isPosterFocused != isFocused else { return }

                isPosterFocused = isFocused
            }
    }
}
