//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// The Gratis logo wherever upstream showed its own.
///
/// The images are generated from the source artwork by `Tools/Gratis/GenerateArtwork.swift`.
struct GratisLogo: View {

    enum Size {

        /// The mark alone, for toolbars.
        case compact
        /// The lockup, for the splash and the side of settings forms.
        case large
    }

    @AdaptiveLayout
    private var viewLayout

    #if os(iOS)
    @Environment(\.colorScheme)
    private var colorScheme
    #endif

    var size: Size = .large
    var showsMakerLine: Bool = true

    /// The lockup for the background it sits on. Apple TV is always dark.
    /// On iPhone and iPad the light appearance gets the lockup made for light backgrounds.
    private var lockup: ImageResource {
        #if os(iOS)
        colorScheme == .light ? ImageResource.gratisLockupLight : ImageResource.gratisLockup
        #else
        ImageResource.gratisLockup
        #endif
    }

    @ContentBuilder
    var body: some View {
        VStack(spacing: 12) {
            switch size {
            case .compact:
                Image(.gratisMark)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: viewLayout.value(standard: 30, large: 100))

            case .large:
                Image(lockup)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 400)
            }

            if showsMakerLine {
                Text(verbatim: GratisBrand.makerLine)
                    .font(size == .large ? .callout : .caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: GratisBrand.name))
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
