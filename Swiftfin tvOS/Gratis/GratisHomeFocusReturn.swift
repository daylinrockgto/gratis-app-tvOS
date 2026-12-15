//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI
import UIKit

/// After a film and Back, focus on the home page returns to the card the film was started from.
///
/// Watching a title changes Continue Watching, so the home page rebuilds its rows when the
/// player closes. The card that had focus can be drawn again or moved to the front of its
/// row, and the focus engine then settles somewhere else, often on the banner.
///
/// So the home page remembers which card had focus when a page or the player covered it.
/// When the home page shows again, that card is asked to take focus, and asked again if a
/// rebuild takes focus away, for twenty seconds. The first press that moves focus ends this at
/// once, so the viewer is never pulled back.
///
/// The card can be gone when the page comes back, such as an episode watched to its end, which
/// leaves Continue Watching. Then focus goes to the card now in the same place in the same row:
/// the one that moved up into its place, or the new last card if it was the last. If the row
/// itself is gone, focus goes to the first card of the row now in its place. A row card never
/// sends focus to the banner. Daylin decided on 2026-12-07 that rows keep their place, and a
/// jump to the top of the page loses the viewer's place.
@MainActor
final class GratisHomeFocusReturn: ObservableObject {

    static let shared = GratisHomeFocusReturn()

    /// A card on the home page. A row card is told by its title and its row, since one
    /// title can sit in two rows.
    enum Card: Equatable {

        case banner(String)
        case poster(AnyPoster.ID, row: String?)
    }

    /// Where a row card sat when the page was covered: its row, its place in that row, and the
    /// row's place among the rows of cards, counted from the top with the banner left out.
    struct Place: Equatable {

        let row: String
        let index: Int
        let rowIndex: Int
    }

    struct Request: Equatable {

        let card: Card
        let token = UUID()
    }

    /// How long focus is watched after the home page shows again, and how often. A row can change
    /// some seconds after the page is back, since a row's own refresh waits up to five seconds
    /// after the last one, so the watch is longer than that.
    private static let watchFor: Duration = .seconds(20)
    private static let gap: Duration = .milliseconds(150)
    /// How many times in a row one card is asked for before the watch gives up on it. Each ask
    /// is seen by every card on the page, so a card that cannot take focus, such as one that is
    /// not drawn, is not asked for the whole watch. Asking starts again if focus reached the card
    /// and a rebuild took it away.
    private static let asksPerTarget = 12

    /// The card being asked to take focus. Cards watch this.
    @Published
    private(set) var request: Request?

    /// The card that has focus now.
    private var focused: Card?
    /// The last card to have focus while the home page was in front.
    private var last: Card?
    /// The card that had focus when the home page was covered, and where it sat.
    private var origin: Card?
    private var originPlace: Place?
    /// The card asked for last.
    private var target: Card?
    private var isCovered = false

    /// The page's rows, in order. Set by the home page.
    private weak var staging: GratisRowStaging?

    private var window: Task<Void, Never>?
    private var moveObserver: NSObjectProtocol?

    /// Card titles and the last outcome, for the debug report.
    private var titles: [String: String] = [:]
    private var asks = 0
    private var lastStop: String?

    private init() {}

    #if DEBUG
    var report: [String: Any] {
        [
            "origin": origin.flatMap { titles[key($0)] } ?? "none",
            "originPlace": originPlace.map { ["row": $0.row, "index": $0.index, "rowIndex": $0.rowIndex] } ?? "none",
            "focused": focused.flatMap { titles[key($0)] } ?? "none",
            "isOnOrigin": origin != nil && focused == origin,
            "target": target.map(describe) ?? "none",
            "isOnTarget": target != nil && focused == target,
            "isAsking": window != nil,
            "asks": asks,
            "lastStop": lastStop ?? "none",
        ]
    }
    #endif

    /// The card's row and its place in the row now, for the debug report and the focus notes.
    private func describe(_ card: Card) -> String {
        guard case let .poster(id, row) = card, let row else { return titles[key(card)] ?? "a banner card" }

        let rows = cardRows()
        let index = rows.first(where: { $0.id == row })?.gratisCardIDs.firstIndex(of: id)

        return titles[key(card)] ?? "row \(row), card \(index.map(String.init) ?? "not found")"
    }

    private func key(_ card: Card) -> String {
        "\(card)"
    }

    // MARK: - Cards

    func took(_ card: Card, title: String) {
        focused = card

        if !isCovered {
            last = card
            // Only the cards that matter are kept: the one with focus and the one focus left from.
            titles = titles.filter { $0.key == origin.map(key) }
            titles[key(card)] = title
        }
    }

    func lost(_ card: Card) {
        guard focused == card else { return }

        focused = nil
    }

    // MARK: - The home page

    /// The home page hands over the object that holds its rows.
    func attach(_ staging: GratisRowStaging) {
        self.staging = staging
    }

    func pageWasCovered() {
        stop()
        isCovered = true
        origin = last
        originPlace = last.flatMap(place)
    }

    func pageWasUncovered() {
        isCovered = false

        guard let origin else { return }

        start(for: origin)
    }

    func pageWentAway() {
        stop()
        isCovered = false
        focused = nil
        last = nil
        origin = nil
        originPlace = nil
        target = nil
        titles = [:]
    }

    // MARK: - Rows

    /// The rows of cards on the page now, in order, banner left out. A row with no cards is not drawn.
    private func cardRows() -> [any GratisHomeCardRow] {
        (staging?.groups ?? [])
            .compactMap { $0 as? any GratisHomeCardRow }
            .filter { $0.gratisCardCount > 0 }
    }

    private func place(of card: Card) -> Place? {
        guard case let .poster(id, row) = card, let row else { return nil }

        let rows = cardRows()

        guard let rowIndex = rows.firstIndex(where: { $0.id == row }),
              let index = rows[rowIndex].gratisCardIDs.firstIndex(of: id) else { return nil }

        return Place(row: row, index: index, rowIndex: rowIndex)
    }

    /// The card to give focus to now. The card focus left if it is still in its row. If it is not,
    /// the card now in its place in that row, or that row's last card. If the row is gone, the first
    /// card of the row now in its place. A banner card, or a row card whose place is not known, is
    /// asked for as it is.
    private func resolve(_ origin: Card, place: Place?) -> Card {
        guard case let .poster(id, row) = origin, let row, let place else { return origin }

        let rows = cardRows()

        if let sameRow = rows.first(where: { $0.id == row }) {
            let ids = sameRow.gratisCardIDs

            guard !ids.contains(id), ids.isNotEmpty else { return origin }

            return .poster(ids[min(place.index, ids.count - 1)], row: row)
        }

        guard rows.isNotEmpty else { return origin }

        let inItsPlace = rows[min(place.rowIndex, rows.count - 1)]

        guard let first = inItsPlace.gratisCardIDs.first else { return origin }

        return .poster(first, row: inItsPlace.id)
    }

    // MARK: - Asking

    private func start(for origin: Card) {
        stop()

        let originPlace = originPlace
        target = nil

        // A press that moves focus has a direction. Focus moved by the app or by a rebuild has none.
        moveObserver = NotificationCenter.default.addObserver(
            forName: UIFocusSystem.didUpdateNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext

            guard let context, !context.focusHeading.isEmpty else { return }

            MainActor.assumeIsolated {
                self?.stop(because: "the viewer moved focus")
            }
        }

        asks = 0
        lastStop = nil

        window = Task { @MainActor in
            let end = ContinuousClock.now + Self.watchFor
            var asksForTarget = 0

            while ContinuousClock.now < end {
                try? await Task.sleep(for: Self.gap)

                guard !Task.isCancelled else { return }

                let now = resolve(origin, place: originPlace)

                if now != target {
                    target = now
                    asksForTarget = 0

                    if now != origin {
                        GratisHomeStore.shared.noteFocus("the card focus left is gone, focus goes to \(describe(now))")
                    }
                }

                // Focus reached the card. If a rebuild takes it away, asking starts again.
                guard focused != now else {
                    asksForTarget = 0
                    continue
                }
                guard asksForTarget < Self.asksPerTarget else { continue }

                request = Request(card: now)
                asks += 1
                asksForTarget += 1
            }

            stop(because: "twenty seconds passed, the card has focus: \(target != nil && focused == target)")
        }

        GratisHomeStore.shared.noteFocus("back on the home page, focus goes to the card it left from")
    }

    private func stop(because reason: String? = nil) {
        guard window != nil || moveObserver != nil else { return }

        window?.cancel()
        window = nil

        if let moveObserver {
            NotificationCenter.default.removeObserver(moveObserver)
        }

        moveObserver = nil
        request = nil

        if let reason {
            lastStop = reason
            GratisHomeStore.shared.noteFocus("stopped asking for the card after \(asks) ask(s): \(reason)")
        }
    }
}

extension EnvironmentValues {

    /// Set by the Gratis home page. Cards anywhere else do not take part.
    @Entry
    var gratisHomeFocusReturn: GratisHomeFocusReturn?
}

/// A row card on the home page tells `GratisHomeFocusReturn` when it has focus and takes focus when asked.
private struct GratisHomeCard: ViewModifier {

    @Environment(\.gratisHomeFocusReturn)
    private var focusReturn
    @Environment(\.gratisHomeRowID)
    private var rowID

    let id: AnyPoster.ID
    let title: String

    @ContentBuilder
    func body(content: Content) -> some View {
        if let focusReturn {
            content
                .modifier(Asked(focusReturn: focusReturn, card: .poster(id, row: rowID), title: title))
        } else {
            content
        }
    }

    private struct Asked: ViewModifier {

        @ObservedObject
        var focusReturn: GratisHomeFocusReturn

        let card: GratisHomeFocusReturn.Card
        let title: String

        @FocusState
        private var isFocused: Bool

        @ContentBuilder
        func body(content: Content) -> some View {
            content
                .focused($isFocused)
                .onChange(of: isFocused) { _, isFocused in
                    if isFocused {
                        focusReturn.took(card, title: title)
                    } else {
                        focusReturn.lost(card)
                    }
                }
                .onChange(of: focusReturn.request, initial: true) { _, request in
                    guard let request, request.card == card else { return }

                    isFocused = true
                }
        }
    }
}

extension View {

    /// See `GratisHomeFocusReturn`. Does nothing off the Gratis home page.
    @ContentBuilder
    func gratisHomeCard(_ item: some Poster) -> some View {
        modifier(GratisHomeCard(id: AnyPoster(item).id, title: item.displayTitle))
    }
}
