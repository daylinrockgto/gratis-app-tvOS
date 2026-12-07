//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// Which rows of the home page are built, so that rows far from the screen cost nothing while the page moves.
///
/// Upstream builds every row of a page at once and keeps them. Each row holds its cards in their own hosted
/// views, and every hosted view runs a layout pass on each frame in which it moves, on screen or off. The home
/// page has about 18 rows and 128 cards, so one Up or Down press moved all of them and kept the main thread
/// busy for more than half a second in the Simulator on a Mac. With four rows the same press cost a quarter.
///
/// A row is built while it is within `reach` rows of the row with focus or of a row on screen. Any other row
/// is swapped for an empty space of the height it last had, so the page keeps its length and nothing jumps.
/// The rows either side of the one with focus are always built, so focus always has a real row to move to.
///
/// Rows are built the moment they come near. They are only swapped out once the page has been still for
/// `rest`, because taking a view away while a press is held makes tvOS drop the held press.
///
/// A row that comes back is scrolled to the card focus left it on. Only that card's id is kept for each row,
/// not the row's views. See `GratisRowPosition`.
@MainActor
@Observable
final class GratisRowWindow {

    /// How many rows beyond the one with focus and the ones on screen stay built, above and below.
    static let reach = 2

    /// How long focus and the page must be still before rows that are no longer near are swapped out.
    static let rest: Duration = .seconds(1)

    /// Rows that are never swapped out. The banner is one view, not a row of hosted cards.
    static let alwaysBuilt: Set<String> = ["gratis-home-banner"]

    /// The rows that are built. `nil` until the page has been still once, and until then every row is.
    private(set) var built: Set<Int>?

    @ObservationIgnored
    private var focused: Int?
    @ObservationIgnored
    private var onScreen: Set<Int> = []
    @ObservationIgnored
    private var around: Set<Int> = []
    @ObservationIgnored
    private var heights: [String: CGFloat] = [:]
    @ObservationIgnored
    private var trim: Task<Void, Never>?
    /// The card focus was last on in each row, by the row's id.
    @ObservationIgnored
    private var cards: [String: AnyHashable] = [:]

    func isBuilt(_ index: Int, id: String) -> Bool {
        if Self.alwaysBuilt.contains(id) {
            return true
        }
        // A row that has never been measured has no height to hold its place with.
        guard let built, let height = heights[id], height > 0 else {
            return true
        }

        return built.contains(index)
    }

    func height(of id: String) -> CGFloat {
        heights[id] ?? 0
    }

    func note(height: CGFloat, of id: String) {
        heights[id] = height
    }

    func note(card: AnyHashable, in row: String) {
        cards[row] = card
    }

    func card(in row: String) -> AnyHashable? {
        cards[row]
    }

    func note(index: Int, isOnScreen: Bool) {
        if isOnScreen {
            onScreen.insert(index)
        } else {
            onScreen.remove(index)
        }
        // When the page itself goes off screen every row reports that it left. The last set is kept.
        guard onScreen.isNotEmpty, onScreen != around else { return }

        around = onScreen
        moved()
    }

    func note(index: Int, hasFocus: Bool) {
        // The last row to have focus is kept when focus leaves the page, so the page is as it was on return.
        guard hasFocus, focused != index else { return }

        focused = index
        moved()
    }

    /// The rows near the row with focus and near the rows on screen.
    private var near: Set<Int> {
        var rows = Set<Int>()

        for row in around.union(focused.map { [$0] } ?? []) {
            rows.formUnion((row - Self.reach) ... (row + Self.reach))
        }

        return rows
    }

    /// Rows that are now near are built at once. Rows that no longer are wait until the page is still.
    ///
    /// Building is safe while a press is held. Taking a row away is not: tvOS drops the held press when a
    /// view that can take focus leaves the page, and the page stops moving under the viewer's thumb.
    private func moved() {
        if let built, !near.isSubset(of: built) {
            self.built = built.union(near)
        }

        trim?.cancel()
        trim = Task { [weak self] in
            try? await Task.sleep(for: Self.rest)

            guard !Task.isCancelled, let self else { return }

            if built != near {
                built = near
                GratisHomeStore.shared.noteFocus("rows built now: \(near.sorted().map(String.init).joined(separator: " "))")
            }
        }
    }
}

extension EnvironmentValues {

    /// Set on the Gratis home page on Apple TV. Without it every row is built, as upstream does.
    @Entry
    var gratisRowWindow: GratisRowWindow?
}

/// One row of a page, or the space it takes while it is far from the screen. See `GratisRowWindow`.
struct GratisWindowedRow<Content: View>: View {

    @Environment(\.gratisRowWindow)
    private var window

    @FocusState
    private var hasFocus: Bool

    let id: String
    let index: Int
    let content: Content

    @ContentBuilder
    var body: some View {
        if let window {
            Group {
                if window.isBuilt(index, id: id) {
                    content
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            window.note(height: height, of: id)
                        }
                } else {
                    // It can take focus, so that focus sent far down the page in one step, as tvOS does after
                    // a long held press, has somewhere to land. Focus on the space builds the row.
                    Color.clear
                        .frame(height: window.height(of: id))
                        .focusable()
                        .accessibilityHidden(true)
                }
            }
            .focused($hasFocus)
            .onScrollVisibilityChange(threshold: 0.01) { isOnScreen in
                window.note(index: index, isOnScreen: isOnScreen)
            }
            .onChange(of: hasFocus) { _, hasFocus in
                window.note(index: index, hasFocus: hasFocus)
            }
        } else {
            content
        }
    }
}
