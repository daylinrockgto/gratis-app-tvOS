//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import CollectionHStack
import FactoryKit
import SwiftUI

/// Titles that can be asked for, on Apple TV. A card opens a page that says what the title is, and only a
/// press on Request there sends anything. See `GratisTitleRequest`.
struct GratisTVRequestRow: View {

    @AdaptiveLayout
    private var viewLayout

    @State
    private var asking: GratisRequestTitle?

    let titles: [GratisRequestTitle]
    let title: String

    @ContentBuilder
    var body: some View {
        ContentGroupSection {
            // The same layout as a row of posters, so the cards line up with the rows above and below.
            CollectionHStack(
                uniqueElements: titles,
                layout: .grid(
                    columns: 7,
                    rows: 1,
                    columnTrailingInset: 0
                )
            ) { title in
                GratisTVRequestCard(title: title) {
                    asking = title
                }
            }
            .clipsToBounds(false)
            .insets(horizontal: viewLayout.edgePadding)
            .itemSpacing(viewLayout.itemSpacing)
            .scrollBehavior(.continuousLeadingEdge)
            .contentInsetAdjustmentBehavior(.never)
            .focusSection()
        } header: {
            GratisSearchRowHeading(title: title)
        }
        .focusSection()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .fullScreenCover(item: $asking) { title in
            GratisTVRequestPage(title: title)
        }
    }
}

private struct GratisTVRequestCard: View {

    @ObservedObject
    private var requested: GratisRequestedTitles = .shared

    @State
    private var posterSize: CGSize = .zero

    let title: GratisRequestTitle
    let action: () -> Void

    @ContentBuilder
    var body: some View {
        let subtitle = title.searchSubtitle(isRequested: requested.contains(title))

        Button(action: action) {
            // The parts are laid out as in `PosterButton`, so the label moves out of the way of the lifted card.
            GratisRequestPoster(title: title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .gratisCardShadow()
                .hoverEffect(.highlight)
                .posterAspectRatio(.portrait, contentMode: .fit)
                .frame(width: posterSize.width > 0 ? posterSize.width : nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title.name)
                .accessibilityValue(subtitle)

            VStack(alignment: .leading) {
                Text(title.name)
                    .font(.footnote)
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
        .foregroundStyle(.primary, .secondary)
        .buttonStyle(.borderless)
        .buttonBorderShape(.roundedRectangle)
        .trackingSize($posterSize)
    }
}

/// Says what the title is and asks before anything is sent. The server's answer shows in the same place.
private struct GratisTVRequestPage: View {

    private enum Choice {

        case request
        case cancel
        case done
    }

    @Environment(\.dismiss)
    private var dismiss

    @FocusState
    private var focused: Choice?

    @Injected(\.currentUserSession)
    private var userSession

    @State
    private var answer: GratisTitleRequest.Answer?
    @State
    private var isSending = false

    let title: GratisRequestTitle

    /// Settled when the page opens. The answer takes over from there.
    @State
    private var wasRequested = false

    private var message: String {
        answer?.message ?? (wasRequested ? L10n.gratisAlreadyRequested : L10n.gratisRequestQuestion)
    }

    private func send() {
        guard let userSession, !isSending else { return }

        isSending = true

        Task {
            let answer = await GratisTitleRequest.send(title, userSession: userSession)

            if answer.isAccepted {
                GratisRequestedTitles.shared.insert(title)
            }

            isSending = false
            self.answer = answer
            focused = .done
        }
    }

    @ContentBuilder
    private var buttons: some View {
        HStack(spacing: 40) {
            if answer != nil || wasRequested {
                Button(L10n.done) { dismiss() }
                    .focused($focused, equals: .done)
            } else {
                Button(action: send) {
                    Text(L10n.gratisRequest)
                        .opacity(isSending ? 0 : 1)
                        .overlay {
                            if isSending {
                                ProgressView()
                                    .tint(Color.gratisInk)
                            }
                        }
                }
                .focused($focused, equals: .request)

                Button(L10n.cancel) { dismiss() }
                    .focused($focused, equals: .cancel)
                    .disabled(isSending)
            }
        }
        .buttonStyle(GratisTVRequestButtonStyle())
        .focusSection()
    }

    @ContentBuilder
    var body: some View {
        HStack(alignment: .center, spacing: 90) {
            GratisRequestPoster(title: title)
                .frame(width: 440, height: 660)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 28) {
                Text(title.nameWithYear)
                    .font(.title2)
                    .fontWeight(.bold)
                    .lineLimit(3)
                    .accessibilityAddTraits(.isHeader)

                if let overview = title.overview {
                    Text(overview)
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(8)
                }

                Text(message)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)

                buttons
            }
            .frame(maxWidth: 960, alignment: .leading)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Color.gratisInk
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.2), value: answer)
        .onAppear {
            wasRequested = GratisRequestedTitles.shared.contains(title)
        }
    }
}

/// Acid with ink text on the button that has focus, so it reads from across a room.
private struct GratisTVRequestButtonStyle: ButtonStyle {

    @Environment(\.isFocused)
    private var isFocused

    @ContentBuilder
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isFocused ? Color.gratisInk : .white)
            .padding(.horizontal, 48)
            .frame(minHeight: 76)
            .background(isFocused ? Color.gratisAcid : Color.white.opacity(0.14), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : isFocused ? 1.06 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
