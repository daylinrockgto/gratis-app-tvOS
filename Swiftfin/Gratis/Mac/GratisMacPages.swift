//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import JellyfinAPI
import SwiftUI

/// The Media page of the Mac app: every library with its own Gratis art, as in My Media on the home page.
///
/// Upstream's page puts a still from a random film on each library.
struct GratisMacMediaPage: View {

    @StateObject
    private var viewModel = PagingLibraryViewModel(library: UserViewLibrary(), pageSize: 50)

    @ContentBuilder
    private var tiles: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 320), spacing: 22)], alignment: .leading, spacing: 28) {
                ForEach(viewModel.elements, id: \.id) { element in
                    GratisMacMediaTile(element: element)
                }
            }
            .padding(24)
        }
    }

    @ContentBuilder
    var body: some View {
        ZStack {
            switch viewModel.state {
            case .error:
                viewModel.error.map(ErrorView.init)

            default:
                if viewModel.elements.isEmpty {
                    ProgressView()
                } else {
                    tiles
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            viewModel.refresh()
        }
        .onFirstAppear {
            viewModel.refresh()
        }
    }
}

private struct GratisMacMediaTile: View {

    @Namespace
    private var namespace

    @Router
    private var router

    @State
    private var isUnderPointer = false

    let element: UserViewLibraryElement

    private var art: ImageSource? {
        guard case let .userView(entry) = element else { return nil }

        return entry.snapshot.imageSource(
            .primary,
            itemID: entry.itemID,
            environment: ImageSourceOptions(maxWidth: 320)
        )
    }

    /// Favorites is not a library, so the server has no art for it.
    @ContentBuilder
    private var plainTile: some View {
        ZStack {
            LinearGradient(colors: [.gratisRaised, .gratisSurface], startPoint: .top, endPoint: .bottom)

            VStack(spacing: 10) {
                if case .favorites = element {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 40))
                }

                Text(element.displayTitle)
                    .font(.system(size: 22, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(Color.gratisAcid)
            .padding(12)
        }
    }

    @ContentBuilder
    var body: some View {
        Button {
            element.libraryDidSelectElement(router: router, in: namespace)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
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
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isUnderPointer ? Color.gratisAcid : Color.gratisText)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .onHover { isUnderPointer = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(element.displayTitle)
        .accessibilityAddTraits(.isButton)
    }
}

/// Ink under the window's bar, so its words can be read over any picture that scrolls below them.
struct GratisMacBarShade: View {

    @ContentBuilder
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .gratisInk.opacity(0.94), location: 0),
                .init(color: .gratisInk.opacity(0.84), location: 0.6),
                .init(color: .gratisInk.opacity(0.52), location: 0.82),
                .init(color: .gratisInk.opacity(0), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 56)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Ink over the foot and the left of a title's picture, where its logo and words stand.
struct GratisMacHeaderShade: View {

    @ContentBuilder
    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .gratisInk.opacity(0.72), location: 0),
                    .init(color: .gratisInk.opacity(0.34), location: 0.36),
                    .init(color: .gratisInk.opacity(0), location: 0.7),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            // The picture goes on under the bar.
            .padding(.top, -120)

            LinearGradient(
                stops: [
                    .init(color: .gratisInk.opacity(0), location: 0.3),
                    .init(color: .gratisInk.opacity(0.58), location: 0.68),
                    .init(color: .gratisInk.opacity(0.94), location: 0.92),
                    .init(color: .gratisInk, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }
}

/// What Search shows before anything is typed.
struct GratisMacSuggestions: View {

    let titles: [String]
    let search: (String) -> Void

    @ContentBuilder
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.gratisAcid)

            Text(L10n.gratisMacSearchPrompt)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color.gratisText)

            GratisMacCenteredRows(spacing: 12) {
                ForEach(titles, id: \.self) { title in
                    Suggestion(title: title) { search(title) }
                }
            }
            .frame(maxWidth: 760)
        }
        .padding(24)
    }

    private struct Suggestion: View {

        @State
        private var isUnderPointer = false

        let title: String
        let action: () -> Void

        @ContentBuilder
        var body: some View {
            Button(action: action) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isUnderPointer ? Color.gratisAcid : Color.gratisText)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(isUnderPointer ? Color.gratisAcid.opacity(0.12) : Color.gratisSurface, in: .capsule)
                    .overlay {
                        Capsule().strokeBorder(isUnderPointer ? Color.gratisAcid.opacity(0.38) : Color.gratisEdge)
                    }
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .onHover { isUnderPointer = $0 }
            .animation(.easeOut(duration: 0.18), value: isUnderPointer)
        }
    }
}
#endif
