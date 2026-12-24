//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG

import FactoryKit
import JellyfinAPI
import SwiftUI
import UIKit

/// The long press menu of a card on the UIKit home page: the actions of the SwiftUI card's menu
/// (`BaseItemDtoPosterContextMenu`), in its order. The card's picture is lifted beside it: see `menuPreview`.
@MainActor
enum GratisUIKitHomeMenu {

    static func configuration(
        for item: BaseItemDto,
        router: Router.Wrapper
    ) -> UIContextMenuConfiguration {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: actions(for: item, router: router))
        }
    }

    private static func actions(for item: BaseItemDto, router: Router.Wrapper) -> [UIAction] {
        let isFavorite = item.userData?.isFavorite == true
        let isPlayed = item.userData?.isPlayed == true
        var actions: [UIAction] = []

        if let itemID = item.id {
            actions.append(action(L10n.goToItem, "info.circle") {
                router.route(to: .item(id: itemID))
            })
        }

        if item.type == .episode, let seriesID = item.seriesID {
            actions.append(action(L10n.goToSeries, "tv") {
                router.route(to: .item(id: seriesID))
            })
        }

        if item.canShuffle {
            actions.append(action(ItemActionButton.shuffle.displayTitle, ItemActionButton.shuffle.systemImage) {
                let play = PlayMediaAction { router.route(to: $0) }
                play(intent: PlaybackIntent(item: item, queue: ShuffleMediaPlayerQueue(parent: item)))
            })
        }

        if item.canBePlayed {
            actions.append(action(isPlayed ? L10n.markAsUnplayed : L10n.markAsPlayed, isPlayed ? "circle" : "checkmark.circle") {
                change(item) { try await $0.setPlayed($1, to: !isPlayed) }
            })
        }

        if item.id != nil {
            actions.append(action(isFavorite ? L10n.removeFromFavorites : L10n.addToFavorites, isFavorite ? "heart.slash" : "heart") {
                change(item) { try await $0.setFavorite($1, to: !isFavorite) }
            })
        }

        return actions
    }

    private static func action(_ title: String, _ systemImage: String, run: @escaping @MainActor () -> Void) -> UIAction {
        UIAction(title: title, image: UIImage(systemName: systemImage)) { _ in run() }
    }

    private static func change(_ item: BaseItemDto, _ change: @escaping @MainActor (UserSession, ItemEntry) async throws -> Void) {
        guard let session = Container.shared.currentUserSession() else { return }

        Task { @MainActor in
            do {
                try await change(session, SharedBaseItem(wrappedValue: item).entry)
            } catch {
                session.itemActionErrors.send(error)
            }
        }
    }
}

#endif
