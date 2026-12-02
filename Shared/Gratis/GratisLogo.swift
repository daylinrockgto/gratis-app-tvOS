//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// The Gratis name wherever upstream showed its own logo.
///
/// This is plain type on purpose. The logo is source artwork and must not be
/// redrawn, so swap the text for the lockup image here once the files arrive.
struct GratisLogo: View {

    enum Size {

        /// For toolbars.
        case compact
        /// For the splash and the side of settings forms.
        case large
    }

    var size: Size = .large
    var showsMakerLine: Bool = true

    @ContentBuilder
    var body: some View {
        VStack(spacing: size == .large ? 12 : 2) {
            Text(verbatim: GratisBrand.name)
                .font(size == .large ? .largeTitle : .headline)
                .fontWeight(.heavy)
                .foregroundStyle(.primary)

            if showsMakerLine {
                Text(verbatim: GratisBrand.makerLine)
                    .font(size == .large ? .callout : .caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A settings form with the Gratis name where upstream showed its logo.
@ContentBuilder
func GratisForm(
    @ContentBuilder content: @escaping () -> some View
) -> some View {
    Form(content: content) {
        GratisLogo()
    }
}
