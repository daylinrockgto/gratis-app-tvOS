//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import JellyfinAPI
import SwiftUI

/// The libraries as a row of tiles on the home page, under Next Up, as on Android TV.
///
/// They are the libraries the Media tab lists, without Favorites. A tile is always the library's own art,
/// which has the library's name drawn on it.
struct GratisPhoneMyMediaGroup: ContentGroup {

    let id = "gratis-home-my-media"
    let viewModel: PagingLibraryViewModel<UserViewLibrary> = .init(library: UserViewLibrary(), pageSize: 50)

    var _shouldBeResolved: Bool {
        viewModel.elements.contains(where: \.isGratisLibrary)
    }

    @ContentBuilder
    func body(with viewModel: PagingLibraryViewModel<UserViewLibrary>) -> some View {
        GratisPhoneMyMediaRow(viewModel: viewModel)
    }
}

private extension UserViewLibraryElement {

    var isGratisLibrary: Bool {
        if case .userView = self {
            true
        } else {
            false
        }
    }
}

private struct GratisPhoneMyMediaRow: View {

    @AdaptiveLayout
    private var viewLayout

    @ObservedObject
    var viewModel: PagingLibraryViewModel<UserViewLibrary>

    private var tileWidth: CGFloat {
        viewLayout.value(compact: 124, regular: 150)
    }

    @ContentBuilder
    var body: some View {
        ContentGroupSection {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: viewLayout.itemSpacing) {
                    ForEach(viewModel.elements.filter(\.isGratisLibrary), id: \.id) { element in
                        GratisPhoneMyMediaTile(element: element, width: tileWidth)
                    }
                }
            }
            .contentMargins(.horizontal, viewLayout.edgePadding, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .gratisRowArrows()
        } header: {
            GratisPhoneRowHeading(title: L10n.gratisMyMedia)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.gratisMyMedia)
    }
}

/// The heading of a row that has no page of its own to open.
struct GratisPhoneRowHeading: View {

    let title: String

    @ContentBuilder
    var body: some View {
        Text(title)
            .font(.title3)
            .fontWeight(.semibold)
            .lineLimit(1)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .edgePadding(.horizontal)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct GratisPhoneMyMediaTile: View {

    @Namespace
    private var namespace

    @Router
    private var router

    let element: UserViewLibraryElement
    let width: CGFloat

    private var art: ImageSource? {
        guard case let .userView(entry) = element else { return nil }

        return entry.snapshot.imageSource(
            .primary,
            itemID: entry.itemID,
            environment: ImageSourceOptions(maxWidth: width)
        )
    }

    /// Stands in for art the library does not have.
    @ContentBuilder
    private var plainTile: some View {
        Color.gratisAcid
            .overlay {
                Text(element.displayTitle)
                    .font(.headline)
                    .foregroundStyle(Color.gratisInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 8)
            }
    }

    @ContentBuilder
    var body: some View {
        Button {
            element.libraryDidSelectElement(router: router, in: namespace)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if let art {
                        ImageView(art)
                            .image { (image: UIImage) in
                                GratisLibraryTile.filled(image, for: element)
                            }
                            .failure {
                                plainTile
                            }
                    } else {
                        plainTile
                    }
                }
                .posterStyle(.landscape)
                .matchedTransitionSource(id: "item", in: namespace)
                .gratisPointerLift()

                Text(element.displayTitle)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .frame(width: width)
        }
        .buttonStyle(GratisPhoneCardButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(element.displayTitle)
        .accessibilityAddTraits(.isButton)
    }
}
