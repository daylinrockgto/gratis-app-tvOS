//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG

import JellyfinAPI
import SwiftUI

/// For checking how a card's marks look without changing anything on the server. Launch with
/// `-GratisDebugCardMarks YES`.
///
/// The first five cards of one home row are drawn as if their titles had these marks, on the SwiftUI page and on the
/// UIKit page: recording, favourite and watched together; the count of episodes not watched; the progress bar under
/// the recording and favourite marks; the acid corner; the progress bar alone. The row is the first one of upright
/// posters with five cards or more. Only the picture's marks change: the title, its menu and its page are the real
/// ones, and nothing is sent anywhere.
@MainActor
@Observable
final class GratisDebugCardMarks {

    /// A title as it is drawn with its marks, and the settings it is drawn with.
    struct Marked {

        let item: BaseItemDto
        let configuration: PosterConfiguration
    }

    static let shared = GratisDebugCardMarks()

    static let isOn = UserDefaults.standard.bool(forKey: "GratisDebugCardMarks")

    /// The row whose cards are marked.
    private var row: String?
    /// Each marked title's place in that row.
    private var places: [String: Int] = [:]

    private init() {}

    /// Picks the row. Called with the page's rows before the UIKit page draws them, and when the SwiftUI page has.
    func pick(from groups: [any ContentGroup]) {
        guard Self.isOn else { return }

        let rows = groups.compactMap { $0 as? any GratisHomeCardRow }
        let picked = rows.first { $0.gratisRowDisplayType == .portrait && $0.gratisCardCount >= 5 }

        guard let picked else { return }

        let places = Dictionary(
            (0 ..< 5).compactMap { index in picked.gratisItem(at: index)?.id.map { ($0, index) } },
            uniquingKeysWith: { first, _ in first }
        )

        if row != picked.id || self.places != places {
            row = picked.id
            self.places = places
        }
    }

    /// The title with its marks, or nil for a card that is drawn as it is.
    func marked(_ item: BaseItemDto, row: String?) -> Marked? {
        guard Self.isOn, let row, row == self.row, let id = item.id, let place = places[id] else { return nil }

        var marked = item
        // The item store gives back the real title for a real id.
        marked.id = "gratis-debug-marks-\(id)"

        let hour = 36_000_000_000
        var userData = marked.userData ?? UserItemDataDto(key: id)
        userData.isPlayed = place == 0
        userData.isFavorite = place == 0 || place == 2
        userData.playbackPositionTicks = 0
        userData.playedPercentage = nil
        userData.unplayedItemCount = place == 1 ? 12 : nil

        if place == 2 || place == 4 {
            marked.runTimeTicks = hour
            userData.playbackPositionTicks = hour * 2 / 5
            userData.playedPercentage = 40
        }

        marked.userData = userData
        marked.timerID = place == 0 || place == 2 ? "gratis-debug-marks" : nil

        var configuration = PosterConfiguration.default
        configuration.indicators = .all
        configuration.unplayedStyle = place == 1 ? .count : .indicator

        return Marked(item: marked, configuration: configuration)
    }
}

/// The SwiftUI card's marks, drawn for the marked title instead of the real one.
private struct GratisDebugMarkedOverlay: ViewModifier {

    @Environment(\.gratisHomeRowID)
    private var rowID

    let item: BaseItemDto
    let displayType: PosterDisplayType

    @ContentBuilder
    func body(content: Content) -> some View {
        if let marked = GratisDebugCardMarks.shared.marked(item, row: rowID) {
            PosterIndicatorsOverlay(item: marked.item, posterDisplayType: displayType)
                .environment(\.posterConfiguration, marked.configuration)
        } else {
            content
        }
    }
}
#endif

import JellyfinAPI
import SwiftUI

extension View {

    /// The Gratis hook in a card's marks. Does nothing in a Release build. See `GratisDebugCardMarks`.
    @ContentBuilder
    func gratisDebugMarks(for item: BaseItemDto, displayType: PosterDisplayType) -> some View {
        #if DEBUG
        modifier(GratisDebugMarkedOverlay(item: item, displayType: displayType))
        #else
        self
        #endif
    }
}
