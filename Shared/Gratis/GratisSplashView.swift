//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// Shown while the app starts and while the preset server connects.
struct GratisSplashView: View {

    @ContentBuilder
    var body: some View {
        VStack(spacing: 40) {
            GratisLogo()

            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if targetEnvironment(macCatalyst)
        // The light of the sign in page, which follows it.
        .background { GratisMacBackdrop(isSignIn: true) }
        #else
        .background(Color.gratisInk.ignoresSafeArea())
        #endif
        #if os(iOS)
        // The splash is ink in every appearance, so what sits on it is drawn for dark.
        .environment(\.colorScheme, .dark)
        #endif
    }
}
