//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// Gratis brand values. The full rules are in `docs/BRAND.md` in the hub repo.
enum GratisBrand {

    /// The app name. A proper noun, so it is not translated.
    static let name = "Gratis"

    /// The maker line. A proper noun, so it is not translated.
    static let makerLine = "A Daylin Rockwood Brand"

    /// The URL scheme the app registers in `Info.plist`.
    static let urlScheme = "gratis"
}

extension URL {

    /// The public source of this app. About opens it on iPhone and iPad.
    static let gratisGithub: URL = URL(string: "https://github.com/daylinrockgto/gratis-app-tvOS")!

    /// The licence file in the public source of this app.
    static let gratisGithubLicense: URL = URL(string: "https://github.com/daylinrockgto/gratis-app-tvOS/blob/main/LICENSE.md")!
}

extension AppAppearance {

    /// The appearance before the viewer picks one. Dark on iPhone and iPad.
    /// Apple TV is always dark and does not read this, so it keeps upstream's value.
    static var gratisDefault: AppAppearance {
        #if os(iOS)
        .dark
        #else
        .system
        #endif
    }
}

extension Color {

    /// Acid `#C8FF00`, the only accent.
    static let gratisAcid = Color(uiColor: .gratisAcid)

    /// Ink `#080A08`, the background and anything drawn on acid.
    static let gratisInk = Color(uiColor: .gratisInk)

    /// A picked or first choice in the player: acid in the Mac app, white in the others.
    static var gratisHighlight: Color {
        #if targetEnvironment(macCatalyst)
        .gratisAcid
        #else
        .white
        #endif
    }

    /// The heart of a favorite. The Mac app has no color but acid.
    static var gratisFavorite: Color {
        #if targetEnvironment(macCatalyst)
        .gratisAcid
        #else
        .pink
        #endif
    }
}

extension UIColor {

    static let gratisAcid = UIColor(red: 200 / 255, green: 255 / 255, blue: 0, alpha: 1)

    static let gratisInk = UIColor(red: 8 / 255, green: 10 / 255, blue: 8 / 255, alpha: 1)
}
