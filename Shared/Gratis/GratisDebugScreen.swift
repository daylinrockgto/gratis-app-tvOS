//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG
import FactoryKit
import Foundation
import JellyfinAPI

/// Opens a named screen after sign in, so a Simulator with no remote can be walked.
///
/// Launch a debug build with `-GratisDebugScreen <name>`. Names:
/// - `tab:<index>` selects a tab
/// - `about`, `appSettings`, `customize` open those settings screens
/// - `movie`, `series` open the newest item of that type
/// - `item:<id>` opens an item by id
/// - `play` plays the newest film
/// - `play:<id>` plays an item by id, and `play:<id>@<seconds>` starts it at that position
///
/// The same launch also starts the debug remote and sends any `-GratisDebugGET` requests.
@MainActor
enum GratisDebugScreen {

    /// On the Mac the tabs appear again each time a full screen page closes. The screen is opened once.
    private static var didOpen = false

    static func open(in tabCoordinator: TabCoordinator) async {
        guard !didOpen else { return }

        didOpen = true

        #if os(tvOS)
        GratisDebugRemote.listen()
        #endif

        await GratisDebugRequest.run()

        guard let name = UserDefaults.standard.string(forKey: "GratisDebugScreen") else { return }

        // Let the first tab settle before anything is pushed.
        try? await Task.sleep(for: .seconds(2))

        let parts = name.split(separator: ":", maxSplits: 1).map(String.init)
        let argument = parts.count > 1 ? parts[1] : nil

        switch parts[0] {
        case "tab":
            guard let index = argument.flatMap(Int.init), tabCoordinator.tabs.indices.contains(index) else { return }

            tabCoordinator.selectedTabID = tabCoordinator.tabs[index].item.id

        case "about":
            await tabCoordinator.route(to: .aboutApp)

        case "appSettings":
            await tabCoordinator.route(to: .appSettings)

        case "customize":
            await tabCoordinator.route(to: .customizeSettingsView)

        case "movie":
            guard let item = await newestItem(of: .movie) else { return }

            await tabCoordinator.route(to: .item(item: item))

        case "series":
            guard let item = await newestItem(of: .series) else { return }

            await tabCoordinator.route(to: .item(item: item))

        case "item":
            guard let argument else { return }

            await tabCoordinator.route(to: .item(id: argument))

        case "play":
            guard let userSession = Container.shared.currentUserSession() else { return }

            let target = argument?.split(separator: "@").map(String.init) ?? []
            let found = if let id = target.first {
                try? await userSession.client.send(Paths.getItem(itemID: id, userID: userSession.user.id)).value
            } else {
                await newestItem(of: .movie)
            }

            guard let item = found else { return }

            var configuration = MediaPlaybackConfiguration()

            if target.count > 1, let seconds = Double(target[1]) {
                configuration.startSeconds = .seconds(seconds)
            }

            let session = Container.shared.mediaPlayerManager().play(
                intent: PlaybackIntent(item: item, configuration: configuration),
                userSession: userSession
            )
            await tabCoordinator.route(to: .videoPlayer(session: session))

        default:
            return
        }
    }

    private static func newestItem(of type: BaseItemKind) async -> BaseItemDto? {
        guard let userSession = Container.shared.currentUserSession() else { return nil }

        var parameters = Paths.GetItemsParameters()
        parameters.enableUserData = true
        parameters.includeItemTypes = [type]
        parameters.isRecursive = true
        parameters.limit = 1
        parameters.sortBy = [.dateCreated]
        parameters.sortOrder = [.descending]
        parameters.userID = userSession.user.id

        let response = try? await userSession.client.send(Paths.getItems(parameters: parameters))

        return response?.value.items?.first
    }
}
#endif
