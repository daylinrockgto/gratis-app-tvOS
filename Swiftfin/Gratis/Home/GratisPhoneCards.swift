//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import JellyfinAPI
import SwiftUI

// How a row card looks on the Gratis home page on iPhone and iPad: the marks and the two lines of text the
// Android TV app's cards have. Cards anywhere else in the app are as upstream draws them.

/// A row of the home page, with the picture its episode cards use settled for the row.
///
/// Continue Watching shows a still of the episode you were in. Next Up shows the show's own picture, so a
/// show you have not started yet is known by its artwork.
struct GratisPhoneRowGroup<Library: PagingLibrary>: ContentGroup where Library.Element: LibraryElement, Library.Element: Poster {

    let group: PosterGroup<Library>
    let usesShowArtwork: Bool

    var id: String {
        group.id
    }

    var viewModel: PagingLibraryViewModel<Library> {
        group.viewModel
    }

    var _shouldBeResolved: Bool {
        group._shouldBeResolved
    }

    @ContentBuilder
    func body(with viewModel: PagingLibraryViewModel<Library>) -> some View {
        group.body(with: viewModel)
            .transformEnvironment(\.posterConfiguration) { configuration in
                configuration.useSeriesLandscapeBackdrop = usesShowArtwork
            }
    }
}

/// Next Up without the episodes that are part way through. Those are in Continue Watching already.
struct GratisPhoneNextUpLibrary: BaseItemKindLibrary {

    let libraryItemTypes: [BaseItemKind] = [.episode]
    let parent: TitledLibraryParent = .init(displayTitle: L10n.nextUp, id: "gratis-next-up")

    func shouldRefreshForUserDataChange(environment: NextUpLibrary.Environment) -> Bool {
        true
    }

    func retrievePage(
        environment: NextUpLibrary.Environment,
        pageState: LibraryPageState
    ) async throws -> [ItemPatch] {
        var parameters = Paths.GetNextUpParameters()
        parameters.enableResumable = false
        parameters.enableRewatching = environment.enableRewatching
        parameters.enableUserData = true
        parameters.fields = PosterSubtitleField.itemFields
        parameters.limit = pageState.pageSize
        parameters.startIndex = pageState.pageOffset

        if environment.maxNextUp > 0 {
            parameters.nextUpDateCutoff = Date.now.addingTimeInterval(-environment.maxNextUp)
        }

        let response = try await pageState.userSession.client.send(Paths.getNextUp(parameters: parameters))

        return try pageState.items(from: response)
    }
}

/// The two lines under a card. An episode is its show and number, then its own name. Anything else is its
/// name, then its age rating with the critics' mark at the end of the line.
struct GratisPhoneCardLabel: View {

    @Environment(\.posterConfiguration)
    private var posterConfiguration

    let item: BaseItemDto

    private var title: String {
        guard item.type == .episode, let show = item.seriesName else { return item.displayTitle }
        guard let season = item.parentIndexNumber, let episode = item.indexNumber else { return show }

        return "\(show) S\(season) E\(episode)"
    }

    private var subtitle: String? {
        if item.type == .episode {
            return item.name
        }

        // A field picked under Settings, Customize wins over the age rating.
        let field = posterConfiguration.subtitleField

        return item.posterSubtitle(using: field == .none ? .officialRating : field)
    }

    @ContentBuilder
    private var criticMark: some View {
        if item.type != .episode, let rating = item.criticRating {
            // The mark is a picture of its own colours, and the rating it stands for is read out.
            Image(rating >= 60 ? .tomatoFresh : .tomatoRotten)
                .symbolRenderingMode(.multicolor)
                .foregroundStyle(rating >= 60 ? .red : .green)
                .accessibilityLabel(L10n.criticRating)
                .accessibilityValue(rating.formatted(.number.precision(.fractionLength(0))))
        }
    }

    @ContentBuilder
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.gratisFootnote)
                .foregroundStyle(.primary)

            HStack(spacing: 4) {
                Text(subtitle ?? String.space)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                criticMark
            }
            .font(.gratisCaption)
        }
        .lineLimit(1)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The marks on a card: how many episodes are left or a check, in ink on an acid disc at the top, and how
/// far in you are along the bottom edge. A title you have not started has no mark.
struct GratisPhoneCardMarks: View {

    @AppTheme
    private var theme

    @Environment(\.posterConfiguration)
    private var posterConfiguration

    @ViewContextContains(.isInResume)
    private var isInResume

    let item: BaseItemDto
    let posterDisplayType: PosterDisplayType

    private static let discSize: CGFloat = 22

    private var indicators: PosterIndicator {
        posterConfiguration.indicators
    }

    private var progress: Double? {
        guard indicators.contains(.progress),
              item.progressLabel != nil,
              let progress = item.progressPercentage,
              progress.isFinite
        else { return nil }

        return min(max(progress, 0), 1)
    }

    private var isPlayed: Bool {
        indicators.contains(.played) && !isInResume && progress == nil && item.userData?.isPlayed == true
    }

    private var unplayedCount: Int? {
        guard indicators.contains(.unplayed),
              !isPlayed,
              let count = item.userData?.unplayedItemCount,
              count > 0
        else { return nil }

        return count
    }

    @ContentBuilder
    private func disc(_ label: some View) -> some View {
        label
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(theme.accentColor.overlayColor)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(minWidth: Self.discSize)
            .frame(height: Self.discSize)
            .background(theme.accentColor, in: .capsule)
            .padding(5)
    }

    @ContentBuilder
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear

            if let progress {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(.black.opacity(0.55))

                        Rectangle()
                            .fill(theme.accentColor)
                            .frame(width: geometry.size.width * progress)
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let unplayedCount {
                disc(Text(unplayedCount > 99 ? "99+" : "\(unplayedCount)").monospacedDigit())
                    .accessibilityLabel(L10n.posterAccessibilityUnplayedCount(unplayedCount.formatted()))
            } else if isPlayed {
                disc(Image(systemName: "checkmark"))
                    .accessibilityLabel(L10n.played)
            }
        }
        .overlay(alignment: .topLeading) {
            if indicators.contains(.favorited), item.userData?.isFavorite == true {
                Image(systemName: "heart.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.gratisFavorite)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .padding(8)
                    .accessibilityLabel(L10n.favorited)
            }
        }
        .posterCornerRadius(posterDisplayType)
    }
}
