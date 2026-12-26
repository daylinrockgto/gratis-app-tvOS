//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import JellyfinAPI

/// One row of the home page as the server's Home Screen Sections plugin describes it.
///
/// The server may send the same section name more than once, so the pair of
/// `section` and `additionalData` is the identity.
struct GratisHomeSection {

    /// Sections the app draws from its own libraries, so they stay live while you watch.
    static let nativeSections: Set<String> = [
        "ContinueWatching",
        "ContinueWatchingNextUp",
        "NextUp",
        "MyMedia",
    ]

    /// Titles that are not on the server yet and can be asked for. The server only lists these rows for an
    /// app that says it can draw them. iPhone and iPad do, Apple TV does not.
    static let requestSections: Set<String> = [
        "Discover",
        "DiscoverMovies",
        "DiscoverTV",
    ]

    let section: String
    let title: String
    let additionalData: String?
    let viewMode: String?

    /// The section exactly as the server sent it, kept for the debug report.
    let raw: [String: Any]

    init?(raw: [String: Any]) {
        guard let section = raw["Section"] as? String,
              section.trimmingCharacters(in: .whitespaces).isNotEmpty
        else { return nil }

        self.section = section
        self.title = (raw["DisplayText"] as? String) ?? section
        self.additionalData = raw["AdditionalData"] as? String
        self.viewMode = raw["ViewMode"] as? String
        self.raw = raw
    }

    var key: String {
        "\(section)|\(additionalData ?? "")"
    }

    var id: String {
        "gratis-home-\(key)"
    }

    var isNative: Bool {
        Self.nativeSections.contains(section)
    }

    var isRequest: Bool {
        Self.requestSections.contains(section)
    }

    /// The server says which shape a row's cards take.
    var posterDisplayType: PosterDisplayType {
        viewMode?.caseInsensitiveCompare("Landscape") == .orderedSame ? .landscape : .portrait
    }
}

/// A section with the cards the server sent for it.
struct GratisHomeRow {

    let section: GratisHomeSection
    let patches: [ItemPatch]
    /// The cards of a request row. Those titles are not library items, so they have no patches.
    var requests: [GratisRequestTitle] = []

    /// The same cards with no watch data, for drawing the row again later.
    /// Watch data fetched a while ago must not replace what the app has learned since.
    var patchesWithoutUserData: [ItemPatch] {
        patches.map { patch in
            ItemPatch(
                value: patch.value.withoutUserData,
                fields: patch.fields.subtracting(["UserData"]),
                userDataFields: [],
                program: patch.program,
                scope: patch.scope
            )
        }
    }
}

/// Everything one fetch of the server's home returned.
struct GratisHomeSnapshot {

    let userID: String
    let serverID: String
    let fetchedAt: Date

    /// The section list exactly as the server sent it, kept for the debug report.
    let listed: [[String: Any]]

    /// The sections the server listed, in its order, with repeats of the same
    /// section and additional data removed.
    let sections: [GratisHomeSection]

    /// The rows the app draws from the server, in the server's order.
    /// Sections the app draws itself and sections whose request failed are not here.
    let rows: [GratisHomeRow]

    /// Sections whose own request failed. The row is left out, as on Android TV.
    let failedKeys: [String]
}

/// Why the home page is showing what it shows.
enum GratisHomeSource: String {

    /// The server's rows.
    case server
    /// The Home Screen Sections plugin says it is off.
    case pluginOff
    /// The server did not answer in time, or a request failed.
    case unavailable
    /// Nothing has been built yet.
    case none
}
