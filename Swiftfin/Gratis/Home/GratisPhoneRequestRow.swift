//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import CollectionHStack
import FactoryKit
import JellyfinAPI
import SwiftUI

/// Request a Movie and Request a Show: popular titles that are not on the server yet. A card opens a
/// question, and only a press on Request sends anything. See `GratisTitleRequest`.
struct GratisPhoneRequestGroup: ContentGroup {

    let section: GratisHomeSection
    let viewModel: GratisPhoneRequestViewModel

    var id: String {
        section.id
    }

    var _shouldBeResolved: Bool {
        viewModel.titles.isNotEmpty
    }

    init(section: GratisHomeSection) {
        self.section = section
        self.viewModel = GratisPhoneRequestViewModel(key: section.key)
    }

    @ContentBuilder
    func body(with viewModel: GratisPhoneRequestViewModel) -> some View {
        GratisPhoneRequestRow(viewModel: viewModel, title: section.title)
    }
}

/// The titles of one request row. They come from the set `GratisHomeStore` holds, so reading the row again
/// does not reshuffle it.
final class GratisPhoneRequestViewModel: ViewModel, WithRefresh {

    @Published
    private(set) var titles: [GratisRequestTitle] = []

    private let key: String

    init(key: String) {
        self.key = key

        super.init()
    }

    func refresh() {
        read()
    }

    func refresh() async {
        read()
    }

    private func read() {
        let current = GratisHomeStore.shared.requests(for: key)

        if current != titles {
            titles = current
        }
    }

    /// A title that has been asked for leaves its row.
    func remove(_ title: GratisRequestTitle) {
        GratisHomeStore.shared.didRequest(title)
        titles.removeAll { $0.id == title.id }
    }
}

private struct GratisPhoneRequestRow: View {

    @AdaptiveLayout
    private var viewLayout

    @ObservedObject
    var viewModel: GratisPhoneRequestViewModel

    @State
    private var asking: GratisRequestTitle?
    /// Asked for while the question was up. It leaves the row once the question is closed.
    @State
    private var requested: GratisRequestTitle?

    let title: String

    @ContentBuilder
    var body: some View {
        ContentGroupSection {
            // The same layout as a row of posters, so the cards line up with the rows above and below.
            CollectionHStack(
                uniqueElements: viewModel.titles,
                layout: .minimumWidth(
                    columnWidth: viewLayout.posterMinimumWidth(for: .portrait, size: .small),
                    rows: 1,
                    columnFraction: 0.5
                )
            ) { title in
                Button {
                    asking = title
                } label: {
                    GratisPhoneRequestCard(title: title)
                }
                .buttonStyle(GratisPhoneCardButtonStyle())
            }
            .clipsToBounds(false)
            .insets(horizontal: viewLayout.edgePadding)
            .itemSpacing(viewLayout.itemSpacing)
            .scrollBehavior(.continuousLeadingEdge)
            .contentInsetAdjustmentBehavior(.never)
            .gratisRowArrows()
        } header: {
            GratisPhoneRowHeading(title: title)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .sheet(item: $asking) {
            if let requested {
                viewModel.remove(requested)
            }

            requested = nil
        } content: { title in
            GratisPhoneRequestSheet(title: title) {
                requested = title
            }
        }
    }
}

private struct GratisPhoneRequestCard: View {

    let title: GratisRequestTitle

    @ContentBuilder
    var body: some View {
        VStack(alignment: .leading) {
            GratisRequestPoster(title: title)

            VStack(alignment: .leading, spacing: 2) {
                Text(title.name)
                    .font(.footnote)
                    .foregroundStyle(.primary)

                Text(title.year.map { "\($0)" } ?? String.space)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title.nameWithYear)
        .accessibilityAddTraits(.isButton)
    }
}

private struct GratisRequestPoster: View {

    let title: GratisRequestTitle

    @ContentBuilder
    var body: some View {
        // The colour gives the poster its size before the picture is here. The row measures its cards then.
        Color.secondarySystemFill
            .overlay {
                ImageView(title.posterURL)
                    .failure {
                        Image(systemName: "film")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                    .aspectRatio(contentMode: .fill)
            }
            .clipped()
            .posterStyle(.portrait)
    }
}

/// Says what the title is and asks before anything is sent. The server's answer shows in the same place.
private struct GratisPhoneRequestSheet: View {

    @Environment(\.dismiss)
    private var dismiss

    @Injected(\.currentUserSession)
    private var userSession

    @State
    private var answer: GratisTitleRequest.Answer?
    @State
    private var isSending = false

    let title: GratisRequestTitle
    let onRequested: () -> Void

    private func send() {
        guard let userSession, !isSending else { return }

        isSending = true

        Task {
            let answer = await GratisTitleRequest.send(title, userSession: userSession)

            isSending = false
            self.answer = answer

            if answer.isAccepted {
                onRequested()
                UIDevice.feedback(.success)
            } else {
                UIDevice.feedback(.error)
            }
        }
    }

    @ContentBuilder
    private var heading: some View {
        HStack(alignment: .top, spacing: 16) {
            GratisRequestPoster(title: title)
                .frame(width: 104, height: 156)

            VStack(alignment: .leading, spacing: 8) {
                Text(title.nameWithYear)
                    .font(.title3)
                    .fontWeight(.bold)
                    .accessibilityAddTraits(.isHeader)

                if let overview = title.overview {
                    Text(overview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ContentBuilder
    private func wideButton(_ label: String, isMain: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .fontWeight(.semibold)
                .opacity(isMain && isSending ? 0 : 1)
                .overlay {
                    if isMain, isSending {
                        ProgressView()
                            .tint(Color.gratisInk)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .foregroundStyle(isMain ? Color.gratisInk : .white)
                .background(isMain ? Color.gratisAcid : Color.white.opacity(0.12), in: .capsule)
        }
        .buttonStyle(GratisPhoneCardButtonStyle())
        .disabled(isSending)
    }

    @ContentBuilder
    private var footer: some View {
        VStack(spacing: 12) {
            Text(answer?.message ?? L10n.gratisRequestQuestion)
                .font(.callout)
                .fontWeight(.medium)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if answer == nil {
                wideButton(L10n.gratisRequest, isMain: true, action: send)
                wideButton(L10n.cancel, isMain: false) { dismiss() }
            } else {
                wideButton(L10n.done, isMain: true) { dismiss() }
            }
        }
        .padding(.top, 12)
    }

    @ContentBuilder
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                heading
                    .padding(.top, 28)
            }
            .scrollBounceBehavior(.basedOnSize)

            footer
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .foregroundStyle(.white)
        .presentationBackground(Color.gratisInk)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSending)
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.2), value: answer)
    }
}
