//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI

// What the banner on Apple TV and the banner on iPhone and iPad have in common.

/// The banner's titles do not change while the app runs, so a refresh does nothing.
final class GratisBannerViewModel: ViewModel, WithRefresh {

    let items: [BaseItemDto]

    init(items: [BaseItemDto]) {
        self.items = items

        super.init()
    }

    func refresh() {}

    func refresh() async {}
}

extension BaseItemDto {

    /// The line of facts on a banner card: year, star rating, age rating and two genres, in capitals.
    var gratisBannerFacts: String {
        let genres = (genres ?? []).prefix(2).joined(separator: " · ")

        return [
            productionYear.map { "\($0)" },
            communityRating.map { "★ " + String(format: "%.1f", $0) },
            officialRating,
            genres.isEmpty ? nil : genres,
        ]
            .compactMap(\.self)
            .joined(separator: "   ")
            .uppercased()
    }
}
