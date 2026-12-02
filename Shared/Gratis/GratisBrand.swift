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
}

extension Color {

    /// Acid `#C8FF00`, the only accent.
    static let gratisAcid = Color(uiColor: .gratisAcid)

    /// Ink `#080A08`, the background and anything drawn on acid.
    static let gratisInk = Color(uiColor: .gratisInk)
}

extension UIColor {

    static let gratisAcid = UIColor(red: 200 / 255, green: 255 / 255, blue: 0, alpha: 1)

    static let gratisInk = UIColor(red: 8 / 255, green: 10 / 255, blue: 8 / 255, alpha: 1)
}
