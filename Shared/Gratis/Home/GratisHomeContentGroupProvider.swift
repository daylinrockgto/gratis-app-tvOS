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
/// account, in the server's order, under Continue Watching and Next Up.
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
        guard let snapshot = await GratisHomeStore.shared.currentSnapshot(for: userSession) else {
            let groups = try await stockProvider.makeGroups(environment: environment)

            #if DEBUG
            GratisHomeStore.shared.didBuild(groups)
            #endif

            return groups
        }

        let groups = serverGroups(snapshot: snapshot)

        #if DEBUG
        GratisHomeStore.shared.didBuild(groups)
        #endif

        return groups
    }

    @ContentGroupBuilder
    private func serverGroups(snapshot: GratisHomeSnapshot) -> [any ContentGroup] {
        // The ids are fixed so a rebuild keeps each row, and focus, where it is.
        PosterGroup(
            id: "gratis-home-continue-watching",
            library: ResumeItemsLibrary(mediaTypes: [.video]),
            displayTitle: L10n.continueWatching,
            posterDisplayType: .landscape,
            posterSize: .medium,
            _viewContext: .isInResume
        )

        PosterGroup(
            id: "gratis-home-next-up",
            library: NextUpLibrary()
        )

        snapshot.rows.map { row in
            PosterGroup(
                id: row.section.id,
                library: GratisHomeSectionLibrary(section: row.section),
                displayTitle: row.section.title,
                posterDisplayType: row.section.posterDisplayType
            )
        }
    }
}
