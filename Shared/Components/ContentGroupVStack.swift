//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

struct ContentGroupVStack: View {

    @AdaptiveLayout
    private var viewLayout

    // Gratis: the home page on Apple TV draws its top rows first and the rest a moment later.
    @Environment(\.gratisRowStaging)
    private var rowStaging

    let groups: [any ContentGroup]

    private var spacing: CGFloat {
        viewLayout.value(standard: 20, large: 60)
    }

    @ContentBuilder
    private func makeGroupBody(_ group: some ContentGroup) -> some View {
        group.body(with: group.viewModel)
    }

    @ContentBuilder
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            // Gratis: only the rows up to the limit, while there is one.
            let shown = (rowStaging?.limit).map { Array(groups.prefix($0)) } ?? groups

            ForEach(Array(shown.enumerated()), id: \.element.id) { index, group in
                // Gratis: a row far from the screen is an empty space of its height. See `GratisRowWindow`.
                GratisWindowedRow(
                    id: group.id,
                    index: index,
                    content: makeGroupBody(group)
                        .eraseToAnyView()
                        .coordinatedFocus(group.id)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // Gratis: tells the home page on Apple TV that its rows are here and how many there are. The home
        // page reads the count from `rowStaging`, because its rows sit in a focus scope and a preference
        // stops there. The preference is kept for a page whose rows are not in a scope.
        .preference(key: GratisRowCountKey.self, value: groups.count)
        .onChange(of: groups.count, initial: true) {
            rowStaging?.rows = groups.count
        }
    }
}
