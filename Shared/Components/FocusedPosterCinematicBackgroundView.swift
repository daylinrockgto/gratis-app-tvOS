//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if os(tvOS)
import Defaults
import SwiftUI

struct FocusedPosterCinematicBackgroundView: View {

    @Default(.Customization.Library.cinematicBackground)
    private var isCinematicBackgroundEnabled

    @FocusedValue(\.focusedPoster)
    private var focusedPoster

    // Gratis: no picture behind a page that covers it, and a small one elsewhere. See `GratisPageBackground`.
    @FocusedValue(\.gratisPlainBackground)
    private var gratisPlainBackground

    @ContentBuilder
    var body: some View {
        if isCinematicBackgroundEnabled {
            FadeContentTransitionView(
                item: GratisPageBackground.poster(focusedPoster, plain: gratisPlainBackground),
                debounce: 0.5
            ) { item in
                ImageView(item?.imageSources(for: .landscape, environment: GratisPageBackground.environment) ?? [])
                    .failure {
                        EmptyView()
                    }
                    .aspectRatio(contentMode: .fill)
            }
            .blurred()
            .ignoresSafeArea()
        }
    }
}
#endif
