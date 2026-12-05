//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// The Gratis mark and the maker line at the foot of a settings form on iPhone and iPad.
///
/// Apple TV shows the logo and the maker line beside every settings form.
/// A form on iPhone and iPad has no side, so they go in a last section here.
struct GratisMakerLineSection: View {

    @ContentBuilder
    var body: some View {
        Section {
            GratisLogo(size: .compact)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        }
    }
}
