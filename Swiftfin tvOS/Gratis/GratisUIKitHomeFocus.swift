//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG

import UIKit

/// Where focus goes on the UIKit home page, so that it moves as it does on the SwiftUI page.
///
/// tvOS picks the nearest view in the direction of a press. The SwiftUI page's rows sit in the row package's focus
/// scope, which changes that pick when focus enters a row: a row that has had focus takes it back on the card it left.
/// Here the page's controller asks this object about each press, and refuses tvOS's pick when the row has a card of
/// its own to give focus to.
@MainActor
final class GratisUIKitHomeFocus {

    /// What a press is about to move focus to, or from.
    enum Place: Equatable {

        case card(GratisSpikeCard.ID)
        case heading(row: String)

        var row: String {
            switch self {
            case let .card(id): id.row
            case let .heading(row): row
            }
        }

        var isHeading: Bool {
            if case .heading = self {
                true
            } else {
                false
            }
        }
    }

    /// The card each row last had focus on.
    private var lastCards: [String: GratisSpikeCard.ID] = [:]

    func took(_ id: GratisSpikeCard.ID) {
        lastCards[id.row] = id
    }

    /// The card a press gives focus to instead of tvOS's pick, or nil to leave the pick.
    ///
    /// - Parameters:
    ///   - cards: the cards of the row being entered, in order.
    ///   - fromSelection: the press leaves upstream's cinematic selection, the first row of a server without the home
    ///     screen plugin.
    func card(
        for heading: UIFocusHeading,
        from previous: Place,
        to next: Place,
        cards: [GratisSpikeCard.ID],
        fromSelection: Bool
    ) -> GratisSpikeCard.ID? {
        guard heading.contains(.up) || heading.contains(.down) else { return nil }

        // Within a row: a card to its neighbour, or up from a card to the row's own heading.
        if case .card = previous, previous.row == next.row {
            return nil
        }

        // Going up, a row's heading comes after its cards, and tvOS finds it by itself.
        if next.isHeading, heading.contains(.up) {
            return nil
        }

        // Down from upstream's cinematic selection stops on the next row's heading, where every other Down goes past
        // one. Read from the SwiftUI page's focus report on the Apple TV on 2026-12-23, with the stock rows. This
        // leaves tvOS's pick alone, so it holds only when tvOS itself picks the heading.
        if next.isHeading, heading.contains(.down), fromSelection {
            return nil
        }

        // Every other press that enters a row gives focus to the card it left, or to the first card on a first visit,
        // wherever the press came from. Measured on the SwiftUI page on 2026-12-23: Down from a row's third card goes
        // to the next row's first card, not to the nearest one.
        let target = lastCards[next.row].flatMap { cards.contains($0) ? $0 : nil } ?? cards.first

        return target.flatMap { next == .card($0) ? nil : $0 }
    }
}

#endif
