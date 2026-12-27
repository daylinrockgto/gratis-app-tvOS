//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI
import UIKit

@main
struct SwiftfinApp: App {

    init() {
        #if targetEnvironment(macCatalyst)
        // Gratis: the Mac's greys become the Gratis colours, before the first view asks for one.
        GratisMacPalette.install()
        #endif

        Self.configure()

        UIScrollView.appearance().keyboardDismissMode = .onDrag

        // Sometimes the tab bar won't appear properly on push, always have material background.
        UITabBar.appearance().scrollEdgeAppearance = UITabBarAppearance(idiom: .unspecified)

        SwiftfinSpotlight().addSwiftfinToSpotlight()
    }

    // TODO: move all these to single view and ViewModifiers

    var body: some Scene {
        WindowGroup {
            ThemePreferencesEnvironment {
                OverlayToastView {
                    PreferencesView {
                        WithLocalUserAuthentication {
                            RootView()
                                .supportedOrientations(UIDevice.isPhone ? .portrait : .all)
                        }
                    }
                    .ignoresSafeArea(.container)
                }
                .trackingFrame(for: .layoutContainer)
            }
            #if targetEnvironment(macCatalyst)
            .modifier(GratisMacWindow())
            #endif
        }
        #if targetEnvironment(macCatalyst)
        .defaultSize(width: 1280, height: 800)
            .commands {
                GratisMacCommands()
            }
        #endif
    }
}

extension UINavigationController {

    /// Remove back button text
    override open func viewWillLayoutSubviews() {
        navigationBar.topItem?.backButtonDisplayMode = .minimal

        #if targetEnvironment(macCatalyst)
        // Gratis: the Mac moves some pages' bars into the window's toolbar and leaves others in the page.
        if navigationBar.preferredBehavioralStyle != .pad {
            navigationBar.preferredBehavioralStyle = .pad
        }
        #endif
    }
}
