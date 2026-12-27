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

    /// The Gratis home page on iPhone and iPad: the rows of the television apps, made for touch.
    static var gratisPhoneHome: TabItem {
        let provider = GratisHomeContentGroupProvider()

        return TabItem(
            id: provider.id,
            title: provider.displayTitle,
            systemImage: "house.fill"
        ) {
            GratisPhoneHomePage(provider: provider)
        }
    }
}

/// The home page on plain ink, with the Gratis mark where a page's title would be.
///
/// It also runs the background speed test when it appears, as the Apple TV home page does. See
/// GratisQualityCap.swift.
private struct GratisPhoneHomePage: View {

    @Environment(\.colorScheme)
    private var colorScheme

    let provider: GratisHomeContentGroupProvider

    @ContentBuilder
    var body: some View {
        ContentGroupView(provider: provider)
            .environment(\.gratisHomeRows, true)
            .background {
                // With the light appearance chosen the page stays light, so its dark text can be read.
                if colorScheme == .dark {
                    Color.gratisInk
                        .ignoresSafeArea()
                }
            }
            #if targetEnvironment(macCatalyst)
            // The mark is in the window's bar.
            .toolbar(.hidden, for: .navigationBar)
            #else
            .toolbar(removing: .title)
            .toolbar {
                // The mark is not a button, so it gets no glass behind it.
                if #available(iOS 26, *) {
                    ToolbarItem(placement: .topBarLeading) {
                        GratisLogo(size: .compact, showsMakerLine: false)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        GratisLogo(size: .compact, showsMakerLine: false)
                    }
                }
            }
            #endif
            .onAppear {
                GratisQualityCap.refreshInBackground()
            }
    }
}
#endif
