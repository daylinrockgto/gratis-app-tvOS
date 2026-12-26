//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import FactoryKit
import Foundation
import JellyfinAPI

/// The Gratis home page. Its rows are the ones the Gratis server lists for the
/// account, in the server's order, under Continue Watching and Next Up. A banner of
/// spotlight titles sits on top.
///
/// iPhone and iPad follow the Android TV app: the libraries sit under Next Up, every
/// server row is posters, and the rows of titles to ask for are drawn where the
/// server lists them.
///
/// Continue Watching and Next Up come from the app's own libraries, so they stay
/// live while you watch. The server's rows are held as one set by `GratisHomeStore`.
/// If the server's plugin is off, fails or takes too long, the stock home is drawn.
struct GratisHomeContentGroupProvider: ContentGroupProvider {

    @Injected(\.currentUserSession)
    var userSession: UserSession?

    let displayTitle: String = L10n.home
    let id: String = "gratis-home-content-group-provider"

    private let stockProvider = DefaultContentGroupProvider()

    var refreshRequests: AnyPublisher<ContentGroupRefreshRequest, Never> {
        let libraryChanges = (userSession?.userLibraryChanges ?? Combine.Empty().eraseToAnyPublisher())
            .map { ContentGroupRefreshRequest() }

        return GratisHomeStore.shared
            .staleRequests
            .merge(with: libraryChanges)
            .eraseToAnyPublisher()
    }

    func makeGroups(environment: Empty) async throws -> [any ContentGroup] {
        guard let userSession else { return [] }

        // A server that cannot be reached shows the retry line after 8 s, before any other call is made.
        try await GratisServerCheck.ensureReachable(userSession)

        // The banner's titles are asked for alongside the rows. The rows do not
        // wait for them.
        GratisSpotlightStore.shared.prepare(for: userSession)

        guard let snapshot = await GratisHomeStore.shared.currentSnapshot(for: userSession) else {
            let groups = try await stockProvider.makeGroups(environment: environment)

            #if DEBUG
            GratisHomeStore.shared.didBuild(groups)
            #endif

            return groups
        }

        #if os(iOS)
        // A phone's connection can bring the short list in after the rows. It gets a moment.
        await GratisSpotlightStore.shared.settle(within: 3)
        #endif

        // The banner is drawn if its titles are here now. A list that comes later
        // joins the next set of rows.
        let banner = GratisHomeStore.shared.banner(
            for: snapshot,
            arrived: GratisSpotlightStore.shared.arrived(for: userSession)
        )
        #if os(tvOS)
        let groups = serverGroups(snapshot: snapshot, spotlight: banner)
        #else
        let groups = phoneGroups(snapshot: snapshot, spotlight: banner)
        #endif

        #if DEBUG
        GratisHomeStore.shared.didBuild(groups)
        #endif

        return groups
    }

    #if os(tvOS)
    @ContentGroupBuilder
    private func serverGroups(snapshot: GratisHomeSnapshot, spotlight: GratisSpotlight?) -> [any ContentGroup] {
        // No list, or a list with nothing to draw, means no banner.
        if let spotlight, spotlight.items.isNotEmpty {
            GratisBannerContentGroup(items: spotlight.items)
        }

        // The ids are fixed so a rebuild keeps each row, and focus, where it is.
        // On Apple TV the Continue Watching heading is plain text, not a button. Up from
        // a Continue Watching card goes straight to the banner in one press, the same as
        // Down from the banner lands on a card. Every other heading opens its full row.
        PosterGroup(
            id: "gratis-home-continue-watching",
            library: ResumeItemsLibrary(mediaTypes: [.video]),
            displayTitle: L10n.continueWatching,
            posterDisplayType: .landscape,
            posterSize: Self.cardImageSize(.landscape),
            environment: .init(isHeaderButtonEnabled: false, viewContext: .isInResume)
        )

        PosterGroup(
            id: "gratis-home-next-up",
            library: NextUpLibrary(),
            posterSize: Self.cardImageSize(.portrait)
        )

        snapshot.rows.map { row in
            PosterGroup(
                id: row.section.id,
                library: GratisHomeSectionLibrary(section: row.section),
                displayTitle: row.section.title,
                posterDisplayType: row.section.posterDisplayType,
                posterSize: Self.cardImageSize(row.section.posterDisplayType)
            )
        }
    }

    /// The size of the picture a row card asks the server for on Apple TV.
    ///
    /// On Apple TV a row is five landscape cards or seven portrait cards across, 328 and
    /// 223 points wide. Upstream asks for a 500 point picture for every card there, which
    /// on a 4K screen is 1000 pixels for a card 656 or 446 pixels wide. The larger picture
    /// costs more to decode and to draw each time a row scrolls in. The card with focus
    /// grows by about an eighth, to 368 points for a landscape card in a screen capture
    /// of the Apple TV, so the width leaves room for that. Only the width is limited.
    private static func cardImageSize(_ type: PosterDisplayType) -> PosterDisplayType.Size {
        .custom(width: type == .landscape ? 380 : 260)
    }
    #else
    /// The Android TV app's page, in its order: the banner, Continue Watching, Next Up, My Media, then the
    /// server's rows in the server's order.
    @ContentGroupBuilder
    private func phoneGroups(snapshot: GratisHomeSnapshot, spotlight: GratisSpotlight?) -> [any ContentGroup] {
        // No list, or a list with nothing to draw, means no banner.
        if let spotlight, spotlight.items.isNotEmpty {
            GratisPhoneBannerContentGroup(items: spotlight.items)
        }

        GratisPhoneRowGroup(
            group: PosterGroup(
                id: "gratis-home-continue-watching",
                library: ResumeItemsLibrary(mediaTypes: [.video]),
                displayTitle: L10n.continueWatching,
                posterDisplayType: .landscape,
                posterSize: .medium,
                _viewContext: .isInResume
            ),
            usesShowArtwork: false
        )

        GratisPhoneRowGroup(
            group: PosterGroup(
                id: "gratis-home-next-up",
                library: GratisPhoneNextUpLibrary(),
                posterDisplayType: .landscape,
                posterSize: .medium
            ),
            usesShowArtwork: true
        )

        GratisPhoneMyMediaGroup()

        snapshot.rows.map { row -> any ContentGroup in
            if row.section.isRequest {
                GratisPhoneRequestGroup(section: row.section)
            } else {
                // Every server row is posters here, as on Android TV, also where the server says landscape.
                PosterGroup(
                    id: row.section.id,
                    library: GratisHomeSectionLibrary(section: row.section),
                    displayTitle: row.section.title
                )
            }
        }
    }
    #endif
}
