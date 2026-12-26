//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// The titles asked for since the app started. A card reads this, so it says Requested the moment the request
/// went through and the row around it stays as it is.
@MainActor
final class GratisRequestedTitles: ObservableObject {

    static let shared = GratisRequestedTitles()

    @Published
    private var ids: Set<GratisRequestTitle.ID> = []

    private init() {}

    func contains(_ title: GratisRequestTitle) -> Bool {
        title.isRequested || ids.contains(title.id)
    }

    func insert(_ title: GratisRequestTitle) {
        ids.insert(title.id)
    }
}

extension GratisRequestTitle {

    /// The line under the name in a search. A film and a show can share a name and a year. A title that is
    /// asked for says that first, because a phone card has room for about two words.
    func searchSubtitle(isRequested: Bool) -> String {
        let year = year.map { "\($0)" }
        let parts = isRequested
            ? [L10n.gratisRequested, year]
            : [year, kind == .movie ? L10n.movie : L10n.gratisShow]

        return parts
            .compactMap(\.self)
            .joined(separator: " · ")
    }
}

/// The picture of a title that can be asked for. It comes from the film database, not from the server.
struct GratisRequestPoster: View {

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
