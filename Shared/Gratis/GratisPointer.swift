//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// What the Mac app adds for a pointer. Nothing on the other platforms.
extension View {

    /// Arrows at both ends of a row of cards, up while the pointer is over the row, because a mouse wheel does not
    /// scroll sideways. A row that comes to rest on its cards says how far apart they are.
    @ContentBuilder
    func gratisRowArrows(step: CGFloat? = nil) -> some View {
        #if targetEnvironment(macCatalyst)
        modifier(GratisMacRowArrows(step: step))
        #else
        self
        #endif
    }

    /// A card comes forward a little under the pointer.
    @ContentBuilder
    func gratisPointerLift() -> some View {
        #if targetEnvironment(macCatalyst)
        modifier(GratisMacPointerLift())
        #else
        self
        #endif
    }

    /// The Mac's own page background is grey, where the other platforms have black.
    @ContentBuilder
    func gratisPageBackground() -> some View {
        #if targetEnvironment(macCatalyst)
        containerBackground(for: .navigation) {
            GratisMacBackdrop()
        }
        #else
        self
        #endif
    }

    /// The Mac gives a sheet the size of a note. Settings and sign in are pages.
    @ContentBuilder
    func gratisSheetSize() -> some View {
        #if targetEnvironment(macCatalyst)
        frame(minWidth: 620, idealWidth: 620, minHeight: 640, idealHeight: 640)
            .presentationSizing(.fitted)
            .presentationBackground(Color.gratisInk)
            .gratisPlainButtons()
        #else
        self
        #endif
    }

    /// A page in full screen starts with the Mac's own grey buttons, as the root of the app does. See `GratisMacWindow`.
    @ContentBuilder
    func gratisPlainButtons() -> some View {
        #if targetEnvironment(macCatalyst)
        buttonStyle(.borderless)
            .foregroundStyle(Color.gratisText, Color.gratisMuted, Color.gratisFaint)
            .scrollContentBackground(.hidden)
            .tint(Color.gratisAcid)
        #else
        self
        #endif
    }
}

/// The Mac's footnote and caption are ten points, too small under a card. Every other platform keeps its own.
extension Font {

    static var gratisFootnote: Font {
        #if targetEnvironment(macCatalyst)
        .body
        #else
        .footnote
        #endif
    }

    static var gratisCaption: Font {
        #if targetEnvironment(macCatalyst)
        .callout
        #else
        .caption
        #endif
    }
}
