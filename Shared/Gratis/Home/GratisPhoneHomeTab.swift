//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if os(iOS)
import SwiftUI

extension TabItem {

    /// The home page on iPhone and iPad: upstream's home, which also runs the background speed test when it
    /// appears, as the Apple TV home page does. See GratisQualityCap.swift.
    static var gratisPhoneHome: TabItem {
        let provider = DefaultContentGroupProvider()

        return TabItem(
            id: provider.id,
            title: provider.displayTitle,
            systemImage: "house.fill"
        ) {
            ContentGroupView(provider: provider)
                .onAppear {
                    GratisQualityCap.refreshInBackground()
                }
        }
    }
}
#endif
