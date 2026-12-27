//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import SwiftUI

extension VideoPlayer.PlaybackControls.Toolbar.ActionButtons {

    /// Google's Cast library has no Mac build, so the Mac app has no cast button.
    struct PlaybackDestination: View {

        @ContentBuilder
        var body: some View {
            EmptyView()
        }
    }
}
#endif
