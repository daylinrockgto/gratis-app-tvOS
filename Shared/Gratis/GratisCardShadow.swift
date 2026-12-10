//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI
import UIKit

/// The soft shadow under a card, from a picture drawn once, in place of a live shadow.
///
/// Upstream gives every card `shadow(radius: 4, y: 2)`. A live shadow makes the render server draw the
/// card into a buffer of its own and blur it, on every frame in which the card moves. On the Apple TV
/// home page that was about 53 of the 59 offscreen passes in a frame and took the render from 7 ms a
/// frame to 21 ms, on a 16.7 ms budget (measured 2026-12-08 with five single Downs).
///
/// The shadow of a card is the shadow of a rectangle, and it is the same for every card. So it is drawn
/// once, as a small picture whose middle stretches, and put behind the card. The render server then
/// draws a picture and no buffer is needed.
///
/// Only for cards whose shape is a full rectangle. A logo or any other shape keeps `subtleShadow()`.
struct GratisCardShadow: ViewModifier {

    /// Upstream's shadow: black at a third, 4 points of blur, 2 points down.
    private static let blur: CGFloat = 4
    private static let drop: CGFloat = 2
    private static let opacity: CGFloat = 0.33

    /// How far the picture reaches past the card on every side. The shadow has faded out before that.
    private static let reach: CGFloat = 16
    /// How much of the card's edge is kept at each corner, where the shadow curves.
    private static let corner: CGFloat = 16

    private static var cap: CGFloat {
        reach + corner
    }

    #if DEBUG
    /// `-GratisDebugLiveCardShadow YES` draws upstream's live shadow, to compare the two.
    private static let isLive = UserDefaults.standard.bool(forKey: "GratisDebugLiveCardShadow")
    #endif

    /// The shadow of a rectangle with nothing in the rectangle's place, drawn once.
    private static let picture: UIImage = {
        let side = cap * 2 + 1
        let size = CGSize(width: side, height: side)
        // The rectangle is drawn far to the side, off the picture, and only its shadow lands on it.
        let away = side * 4

        return UIGraphicsImageRenderer(size: size).image { context in
            let card = CGRect(origin: .zero, size: size)
                .insetBy(dx: reach, dy: reach)
                .offsetBy(dx: away, dy: 0)

            context.cgContext.setShadow(
                offset: CGSize(width: -away, height: drop),
                blur: blur * 2,
                color: UIColor.black.withAlphaComponent(opacity).cgColor
            )
            UIColor.black.setFill()
            context.fill(card)
        }
    }()

    @ContentBuilder
    func body(content: Content) -> some View {
        #if DEBUG
        if Self.isLive {
            content.shadow(radius: Self.blur, y: Self.drop)
        } else {
            drawnOnce(content)
        }
        #else
        drawnOnce(content)
        #endif
    }

    @ContentBuilder
    private func drawnOnce(_ content: Content) -> some View {
        content
            .background {
                Image(uiImage: Self.picture)
                    .resizable(
                        capInsets: EdgeInsets(top: Self.cap, leading: Self.cap, bottom: Self.cap, trailing: Self.cap),
                        resizingMode: .stretch
                    )
                    .padding(-Self.reach)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

extension View {

    /// Upstream's `subtleShadow()` for a card that is a full rectangle. On Apple TV the shadow is a picture
    /// drawn once. See `GratisCardShadow`. On iPhone and iPad it is upstream's shadow.
    @ContentBuilder
    func gratisCardShadow() -> some View {
        #if os(tvOS)
        modifier(GratisCardShadow())
        #else
        subtleShadow()
        #endif
    }
}
