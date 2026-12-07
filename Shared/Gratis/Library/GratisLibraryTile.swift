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

/// The picture on a library tile of the Media tab.
///
/// A tile is landscape. Upstream took whatever picture a random item had and pulled it to the
/// tile's shape, so a library whose items only have portrait posters showed a poster stretched wide.
///
/// Here a random picture is always a backdrop, in this order:
/// 1. A random item of the library that has a backdrop.
/// 2. For a library of sets where no set has one: a random set, then a random film inside it that has one.
/// 3. The library's own tile art, which already carries the library's name, so it gets no title over it.
///
/// Whatever the picture is, it fills the tile and is cropped. It is never stretched.
@MainActor
enum GratisLibraryTile {

    /// What a tile shows.
    struct Pick {

        var sources: [ImageSource] = []
        /// The library's own tile art. It has the library's name drawn on it.
        var isLibraryArt = false
    }

    /// How wide a random picture is asked for, in points. The request multiplies by the screen's scale.
    static var pictureWidth: CGFloat {
        #if os(tvOS)
        // A tile on Apple TV is 390 points wide and 430 with focus.
        430
        #else
        200
        #endif
    }

    private static let ownArtWidth: CGFloat = 500
    private static let candidates = 3

    // MARK: - Picking

    static func pick(for element: UserViewLibraryElement, useRandomImage: Bool) async -> Pick {
        var pick = Pick()
        var kind = "none"
        var items: [BaseItemDto] = []

        switch element {
        case .favorites:
            items = await randomItems(parentID: nil, types: BaseItemKind.supportedCases, filters: [.isFavorite])
            kind = "random"

        case let .userView(entry):
            let library = entry.snapshot

            if useRandomImage {
                (items, kind) = await randomItems(in: library)
            }

            if items.isEmpty {
                pick.sources = [
                    library.imageSource(.primary, itemID: entry.itemID, environment: ImageSourceOptions(maxWidth: ownArtWidth)),
                ]
                    .compactMap(\.self)
                pick.isLibraryArt = true
                kind = "library art"
            }
        }

        if items.isNotEmpty {
            pick.sources = items.compactMap { item in
                item.imageSource(.backdrop, itemID: item.id, environment: ImageSourceOptions(maxWidth: pictureWidth))
            }
        }

        #if DEBUG
        notePick(
            for: element,
            kind: pick.sources.isEmpty ? "none" : kind,
            items: items
        )
        #endif

        return pick
    }

    private static func randomItems(in library: BaseItemDto) async -> ([BaseItemDto], String) {
        if library.collectionType == .livetv {
            return await (randomItems(parentID: nil, types: [.tvProgram, .liveTvProgram]), "random")
        }

        let direct = await randomItems(parentID: library.id, types: BaseItemKind.supportedCases)

        guard direct.isEmpty, library.collectionType == .boxsets else {
            return (direct, "random")
        }

        // A library of sets where no set has a backdrop.
        let sets = await randomItems(parentID: library.id, types: [.boxSet], withBackdrop: false)

        for set in sets {
            let films = await randomItems(parentID: set.id, types: nil, isRecursive: false, limit: 1)

            if films.isNotEmpty {
                return (films, "film of a set")
            }
        }

        return ([], "none")
    }

    private static func randomItems(
        parentID: String?,
        types: [BaseItemKind]?,
        filters: [ItemTrait]? = nil,
        withBackdrop: Bool = true,
        isRecursive: Bool = true,
        limit: Int = candidates
    ) async -> [BaseItemDto] {
        guard let userSession = Container.shared.currentUserSession() else { return [] }

        var parameters = Paths.GetItemsParameters()
        parameters.filters = filters
        parameters.imageTypes = withBackdrop ? [.backdrop] : nil
        parameters.includeItemTypes = types
        parameters.isRecursive = isRecursive
        parameters.limit = limit
        parameters.parentID = parentID
        parameters.sortBy = [.random]
        parameters.userID = userSession.user.id

        let response = try? await userSession.send(Paths.getItems(parameters: parameters))

        return response?.value.items ?? []
    }

    // MARK: - Drawing

    /// The picture at its own shape, filling the space it is given and cropped to it.
    @ContentBuilder
    static func filled(_ image: UIImage, for element: UserViewLibraryElement) -> some View {
        Color.clear
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
            .clipped()
            #if DEBUG
            .onAppear {
                noteSize(of: image, for: element)
            }
            #endif
    }

    // MARK: - Debug list

    #if DEBUG
    /// What each tile picked, in the order the tiles asked. Read by the debug status.
    private(set) static var debugPicks: [[String: Any]] = []

    private static func notePick(for element: UserViewLibraryElement, kind: String, items: [BaseItemDto]) {
        var record: [String: Any] = [
            "id": element.id,
            "library": element.displayTitle,
            "kind": kind,
            "imageType": kind == "none" ? "none" : (kind == "library art" ? "Primary" : "Backdrop"),
        ]

        if case let .userView(entry) = element {
            record["collectionType"] = entry.snapshot.collectionType?.rawValue
        }

        record["item"] = items.first?.displayTitle
        record["itemType"] = items.first?.type?.rawValue
        record["others"] = items.dropFirst().map(\.displayTitle)

        debugPicks.removeAll { $0["id"] as? String == element.id }
        debugPicks.append(record)
    }

    private static func noteSize(of image: UIImage, for element: UserViewLibraryElement) {
        guard let index = debugPicks.firstIndex(where: { $0["id"] as? String == element.id }) else { return }

        let width = image.size.width * image.scale
        let height = image.size.height * image.scale

        debugPicks[index]["pixelWidth"] = Int(width)
        debugPicks[index]["pixelHeight"] = Int(height)
        debugPicks[index]["ratio"] = height > 0 ? (width / height * 100).rounded() / 100 : 0
    }
    #endif
}
