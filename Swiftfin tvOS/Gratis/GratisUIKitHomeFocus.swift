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
    func card(for heading: UIFocusHeading, from previous: Place, to next: Place, cards: [GratisSpikeCard.ID]) -> GratisSpikeCard.ID? {
        guard heading.contains(.up) || heading.contains(.down) else { return nil }

        // Within a row: a card to its neighbour, or up from a card to the row's own heading.
        if case .card = previous, previous.row == next.row {
            return nil
        }

        // Going up, the heading above a row is not on the way: it belongs to the row below it. Going down, a heading
        // is reached before its cards, and the SwiftUI page goes past it to a card.
        if next.isHeading, !heading.contains(.down) {
            return nil
        }

        let last = lastCards[next.row].flatMap { cards.contains($0) ? $0 : nil }
        let target = next.isHeading ? last ?? cards.first : last

        return target.flatMap { next == .card($0) ? nil : $0 }
    }
}

/// What the page shows while its rows load. It takes focus, as the SwiftUI page's spinner does, so focus is on the page
/// when the rows arrive and goes to the first card, not to the tabs.
final class GratisUIKitHomeSpinner: UIView {

    private let indicator = UIActivityIndicatorView(style: .large)

    var isWaiting = true {
        didSet {
            isHidden = !isWaiting

            if isWaiting {
                indicator.startAnimating()
            } else {
                indicator.stopAnimating()
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        accessibilityIdentifier = "gratis-uikit-home-loading"
        indicator.color = .white
        indicator.startAnimating()
        indicator.center = CGPoint(x: bounds.midX, y: bounds.midY)
        indicator.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin]
        addSubview(indicator)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFocused: Bool {
        isWaiting
    }
}

#endif
