//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import JellyfinAPI

/// One server row of the Gratis home page, so it draws as an ordinary `PosterGroup`.
///
/// The cards come from `GratisHomeStore`, which holds one fetched set. Reading the
/// row again does not ask the server, so the row does not reshuffle. Every card the
/// server sent is returned in one page, with no cap.
struct GratisHomeSectionLibrary: BaseItemKindLibrary {

    let hasNextPage: Bool = false
    let key: String
    let libraryItemTypes: [BaseItemKind] = [.movie, .series, .episode]
    let parent: TitledLibraryParent

    init(section: GratisHomeSection) {
        self.key = section.key
        self.parent = .init(displayTitle: section.title, id: section.id)
    }

    func retrievePage(
        environment: Empty,
        pageState: LibraryPageState
    ) async throws -> [ItemPatch] {
        // Everything is in the first page.
        guard pageState.pageOffset == 0 else { return [] }

        return GratisHomeStore.shared.patches(for: key)
    }
}
