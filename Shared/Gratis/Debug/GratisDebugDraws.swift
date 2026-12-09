//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation

/// One thing the home page draws that can cost the render server an offscreen pass.
///
/// A debug build launched with `-GratisDebugDrawsOff cardShadow,cardHover` leaves those out, so
/// the cost of each can be measured on the Apple TV one at a time. A Release build draws all
/// of them and compiles the launch argument out.
enum GratisDraws: String, CaseIterable {

    /// The soft shadow under every card.
    case cardShadow
    /// The system's focus effect on a card: the lift, the shine and its own shadow.
    case cardHover
    /// What is drawn over a card's picture: progress, badges.
    case cardOverlay
    /// The blurred placeholder under a card's picture.
    case blurHash
    /// The glass behind a row's heading.
    case headingGlass
    /// The shadow under the banner card with focus.
    case bannerShadow
    /// The banner card's rounded corners.
    case bannerClip
    /// The ink fade on the left of a banner card.
    case bannerFade
    /// The logo, facts and synopsis on a banner card.
    case bannerText
    /// The acid outline on the banner card with focus.
    case bannerOutline
    /// The tab bar across the top.
    case tabBar

    #if DEBUG
    private static let off: Set<GratisDraws> = Set(
        (UserDefaults.standard.string(forKey: "GratisDebugDrawsOff") ?? "")
            .split(separator: ",")
            .compactMap { GratisDraws(rawValue: $0.trimmingCharacters(in: .whitespaces)) }
    )
    #endif

    /// False only in a debug build told to leave this out.
    var isOn: Bool {
        #if DEBUG
        !Self.off.contains(self)
        #else
        true
        #endif
    }
}
