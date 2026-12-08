//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

struct PosterHStackLibrarySection<Library: PagingLibrary>: View
where Library.Element: LibraryElement, Library.Element: Poster {

    @AdaptiveLayout
    private var viewLayout

    private enum FocusSection {

        case header
        case content
    }

    private struct HeaderButtonStyle: ButtonStyle {

        @ContentBuilder
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }

    // Gratis: the home page on Apple TV keeps focus off headings until a card has focus.
    @Environment(\.gratisRowHeadingsTakeFocus)
    private var headingsTakeFocus

    @FocusState
    private var focusedSection: FocusSection?

    @ObservedObject
    var viewModel: PagingLibraryViewModel<Library>

    @Router
    private var router

    let group: PosterGroup<Library>

    private func routeToLibrary() {
        router.route(to: .library(library: viewModel.library, displayTitle: group.displayTitle))
    }

    private var isHeaderFocused: Bool {
        focusedSection == .header
    }

    @ContentBuilder
    private var headerTitle: some View {
        Text(group.displayTitle)
            .font(.title3)
            .fontWeight(.semibold)
            .lineLimit(1)
    }

    @ContentBuilder
    private var header: some View {
        if group.environment.isHeaderButtonEnabled {
            Button(action: routeToLibrary) {
                if viewLayout.isLarge {
                    HStack(spacing: 3) {
                        headerTitle

                        if isHeaderFocused {
                            Image(systemName: "chevron.forward")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .backport
                    .glassEffect(
                        isHeaderFocused && GratisDraws.headingGlass.isOn ? .regular : .identity,
                        in: .capsule
                    )
                    .animation(.easeInOut(duration: 0.15), value: isHeaderFocused)
                    .offset(x: -16)
                } else {
                    HStack(spacing: 3) {
                        headerTitle

                        Image(systemName: "chevron.forward")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .foregroundStyle(.primary, .secondary)
            .disabled(!headingsTakeFocus)
            .accessibilityAction(named: Text(L10n.openLibrary), routeToLibrary)
            .if(viewLayout.isLarge) { $0.buttonStyle(HeaderButtonStyle()) }
        } else {
            headerTitle
                .foregroundStyle(.primary)
        }
    }

    @ContentBuilder
    private var sectionHeader: some View {
        if group.environment.isHeaderButtonEnabled {
            header
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
                .focused($focusedSection, equals: .header)
        } else {
            header
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ContentBuilder
    var body: some View {
        if viewModel.elements.isNotEmpty {
            ContentGroupSection {
                // Gratis: the cards are not built again when only this row's focus state changed.
                GratisSteadyRow(key: GratisRowKey(viewModel.elements.elements, group.posterDisplayType, group.posterSize)) {
                    PosterHStack(
                        elements: viewModel.elements.elements,
                        displayType: group.posterDisplayType,
                        size: group.posterSize
                    ) { element, namespace in
                        element.libraryDidSelectElement(router: router, in: namespace)
                    }
                }
                .equatable()
                .withViewContext(.isThumb)
                // Gratis: a card knows its row, so focus can return to the card a film was started from.
                .environment(\.gratisHomeRowID, group.id)
                .focusSection()
                .focused($focusedSection, equals: .content)
            } header: {
                sectionHeader
                    .edgePadding(.horizontal)
                    .accessibilityAddTraits(.isHeader)
            }
            .focusSection()
            .defaultFocus(
                $focusedSection,
                .content,
                priority: .userInitiated
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(group.displayTitle)
        }
    }
}
