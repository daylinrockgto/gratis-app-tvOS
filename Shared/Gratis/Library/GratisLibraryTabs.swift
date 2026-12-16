//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import FactoryKit
import Foundation
import JellyfinAPI
import SwiftUI

/// Hides the Apple TV's TV Shows tab when the signed-in user's server has no series.
///
/// The tab bar always had a TV Shows tab, and on a server with only films it opened on upstream's "No Items" page.
/// When the tab bar appears this asks the server how many series the user can see, with one request for a single
/// item. The answer is kept for each user, so the next launch draws the right tabs at once. Until a first answer
/// arrives, and whenever the server cannot be asked, the tab stays.
@MainActor
final class GratisLibraryTabs: ObservableObject {

    @Published
    private(set) var hasShows: Bool

    init() {
        hasShows = Self.key().flatMap { UserDefaults.standard.object(forKey: $0) as? Bool } ?? true
    }

    /// Whether a tab is drawn. Only the TV Shows tab is ever left out.
    func isShown(_ item: TabItem) -> Bool {
        hasShows || !(item.systemImage == "tv" && item.displayTitle == L10n.tvShowsCapitalized)
    }

    func refresh() async {
        guard let userSession = Container.shared.currentUserSession(), let key = Self.key() else { return }

        var parameters = Paths.GetItemsParameters()
        parameters.enableTotalRecordCount = true
        parameters.includeItemTypes = [.series]
        parameters.isRecursive = true
        parameters.limit = 1
        parameters.userID = userSession.user.id

        guard let response = try? await userSession.client.send(Paths.getItems(parameters: parameters)),
              let count = response.value.totalRecordCount
        else { return }

        UserDefaults.standard.set(count > 0, forKey: key)

        if hasShows != (count > 0) {
            hasShows = count > 0
        }
    }

    private static func key() -> String? {
        Container.shared.currentUserSession().map { "gratisHasShows.\($0.server.id).\($0.user.id)" }
    }
}
