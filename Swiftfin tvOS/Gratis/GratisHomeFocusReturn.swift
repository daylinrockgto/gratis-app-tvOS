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
/// rebuild takes focus away, for five seconds. The first press that moves focus ends this at
/// once, so the viewer is never pulled back. A card that is no longer on the page, such as
/// a film watched to its end, is not found and focus stays where tvOS put it.
@MainActor
final class GratisHomeFocusReturn: ObservableObject {

    static let shared = GratisHomeFocusReturn()

    /// A card on the home page. A row card is told by its title and its row, since one
    /// title can sit in two rows.
    enum Card: Equatable {

        case banner(String)
        case poster(AnyPoster.ID, row: String?)
    }

    struct Request: Equatable {

        let card: Card
        let token = UUID()
    }

    /// How long the card is asked for after the home page shows again, and how often.
    private static let tries = 34
    private static let gap: Duration = .milliseconds(150)

    /// The card being asked to take focus. Cards watch this.
    @Published
    private(set) var request: Request?

    /// The card that has focus now.
    private var focused: Card?
    /// The last card to have focus while the home page was in front.
    private var last: Card?
    /// The card that had focus when the home page was covered.
    private var origin: Card?
    private var isCovered = false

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
            "focused": focused.flatMap { titles[key($0)] } ?? "none",
            "isOnOrigin": origin != nil && focused == origin,
            "isAsking": window != nil,
            "asks": asks,
            "lastStop": lastStop ?? "none",
        ]
    }
    #endif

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

    func pageWasCovered() {
        stop()
        isCovered = true
        origin = last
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
        titles = [:]
    }

    // MARK: - Asking

    private func start(for origin: Card) {
        stop()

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
            for _ in 0 ..< Self.tries {
                try? await Task.sleep(for: Self.gap)

                guard !Task.isCancelled else { return }

                if focused != origin {
                    request = Request(card: origin)
                    asks += 1
                }
            }

            stop(because: "five seconds passed, the card has focus: \(focused == origin)")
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

    @Environment(\.gratisRowWindow)
    private var window

    let id: AnyPoster.ID
    /// The id the row itself knows the card by.
    let rowElementID: AnyHashable
    let title: String

    @ContentBuilder
    func body(content: Content) -> some View {
        if let focusReturn {
            content
                .modifier(Asked(focusReturn: focusReturn, card: .poster(id, row: rowID), title: title) {
                    // The row remembers the card, so it can come back at it when it is built again.
                    if let rowID {
                        window?.note(card: rowElementID, in: rowID)
                    }
                })
        } else {
            content
        }
    }

    private struct Asked: ViewModifier {

        @ObservedObject
        var focusReturn: GratisHomeFocusReturn

        let card: GratisHomeFocusReturn.Card
        let title: String
        let tookFocus: () -> Void

        @FocusState
        private var isFocused: Bool

        @ContentBuilder
        func body(content: Content) -> some View {
            content
                .focused($isFocused)
                .onChange(of: isFocused) { _, isFocused in
                    if isFocused {
                        focusReturn.took(card, title: title)
                        tookFocus()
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
        modifier(GratisHomeCard(id: AnyPoster(item).id, rowElementID: AnyHashable(item.id), title: item.displayTitle))
    }
}
