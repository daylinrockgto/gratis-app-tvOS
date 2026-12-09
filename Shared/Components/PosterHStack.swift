//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import CollectionHStack
import SwiftUI

struct PosterHStack<
    Data: Collection
>: View where Data.Element: Poster, Data.Index == Int {

    @AdaptiveLayout
    private var viewLayout

    let elements: Data
    let displayType: PosterDisplayType
    let size: PosterDisplayType.Size
    let action: (Data.Element, Namespace.ID) -> Void

    // Gratis: a home row built again is scrolled back to the card focus left it on.
    @StateObject
    private var gratisProxy = CollectionHStackProxy()

    // Gratis: focus that comes back into a home row lands on the card it left.
    @Environment(\.gratisRowWindow)
    private var gratisWindow
    @Environment(\.gratisHomeRowID)
    private var gratisRowID

    private var layout: CollectionHStackLayout {
        #if os(tvOS)
        .grid(
            columns: displayType == .landscape ? 5 : 7,
            rows: 1,
            columnTrailingInset: 0
        )
        #else
        .minimumWidth(
            columnWidth: viewLayout.posterMinimumWidth(for: displayType, size: size),
            rows: 1,
            columnFraction: 0.5
        )
        #endif
    }

    @ContentBuilder
    var body: some View {
        CollectionHStack(
            uniqueElements: elements,
            layout: layout
        ) { item in
            PosterButton(
                item: item,
                displayType: displayType,
                size: size
            ) { namespace in
                action(item, namespace)
            }
        }
        .proxy(gratisProxy)
        #if os(tvOS)
        .gratisFocusReturn(window: gratisWindow, row: gratisRowID)
        #endif
        .clipsToBounds(false)
        .insets(horizontal: viewLayout.edgePadding)
        .itemSpacing(viewLayout.itemSpacing)
        .scrollBehavior(.continuousLeadingEdge)
        .contentInsetAdjustmentBehavior(.never)
        .withViewContext(.isThumb)
        .modifier(GratisRowPosition(proxy: gratisProxy))
    }
}
