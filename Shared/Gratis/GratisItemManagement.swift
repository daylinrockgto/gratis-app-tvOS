//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// The Apple TV app offers no way to manage what is on the server.
///
/// Upstream shows an account with the right permission three actions in a title's menu:
/// Refresh metadata, Subtitles (a search that downloads a subtitle file to the server) and
/// Delete. It was decided on 2026-12-08 that the TV is for watching. On Apple TV those three
/// are never offered, to any account, and they cannot be picked in Settings either. Playing,
/// marking as played, favourites, trailers, shuffle and the playback menu stay.
///
/// The iPhone and iPad app keeps upstream's behaviour.
enum GratisItemManagement {

    /// Whether this app offers the action at all, whatever the account may do.
    static func offers(_ button: ItemActionButton) -> Bool {
        #if os(tvOS)
        switch button {
        case .refresh, .subtitles, .delete:
            false
        default:
            true
        }
        #else
        true
        #endif
    }

    /// The actions a person can choose from in Settings.
    static var offered: [ItemActionButton] {
        ItemActionButton.allCases.filter(offers)
    }

    /// A stored choice of actions without the ones this app does not offer. A choice
    /// stored by an earlier build still holds them.
    static func offered(_ stored: Binding<[ItemActionButton]>) -> Binding<[ItemActionButton]> {
        Binding(
            get: { stored.wrappedValue.filter(offers) },
            set: { stored.wrappedValue = $0.filter(offers) }
        )
    }
}
