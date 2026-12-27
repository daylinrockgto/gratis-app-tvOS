//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import SwiftUI

/// Where the menus reach the pages. The signed-in part of the app registers its tabs here.
@MainActor
@Observable
final class GratisMacNavigation {

    static let shared = GratisMacNavigation()

    /// Home, Media and Search, as places in the tab coordinator.
    static let pageOrder = [0, 2, 1]

    private(set) weak var tabs: TabCoordinator?

    /// Someone is signed in and the tabs are up.
    var isReady: Bool {
        tabs != nil
    }

    private init() {}

    func register(_ tabs: TabCoordinator) {
        self.tabs = tabs
        GratisMacToolbar.shared.install(
            tabs,
            in: UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
        )
    }

    func select(_ index: Int) {
        guard let tabs, tabs.tabs.indices.contains(index) else { return }

        tabs.selectedTabID = tabs.tabs[index].item.id
    }

    /// Opens Search with the insertion point in its field, so typing can start at once.
    func search() {
        select(1)

        Task {
            for _ in 0 ..< 10 {
                try? await Task.sleep(for: .milliseconds(100))

                if let field = searchField, field.becomeFirstResponder() {
                    return
                }
            }
        }
    }

    private var searchField: UISearchBar? {
        let window = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var controllers = [window?.rootViewController].compactMap(\.self)

        while let controller = controllers.popLast() {
            if controller.viewIfLoaded?.window != nil, let search = controller.navigationItem.searchController {
                return search.searchBar
            }

            controllers.append(contentsOf: controller.children)
        }

        return nil
    }

    func open(_ route: NavigationRoute) {
        guard let tabs else { return }

        Task { await tabs.route(to: route) }
    }

    func back() {
        guard let tabs, let tab = tabs.tabs.first(where: { $0.item.id == tabs.selectedTabID }), tab.coordinator.path.isNotEmpty
        else { return }

        tab.coordinator.path.removeLast()
    }
}

/// The menu bar of the Mac app.
struct GratisMacCommands: Commands {

    private var navigation: GratisMacNavigation {
        .shared
    }

    private var player: GratisMacPlayer {
        .shared
    }

    private var isBrowsing: Bool {
        navigation.isReady && !player.isShowing
    }

    @ContentBuilder
    var body: some Commands {
        CommandGroup(replacing: .newItem) {}

        CommandGroup(replacing: .saveItem) {
            Button(L10n.close) { player.closeWindow() }
                .keyboardShortcut("w")
        }

        CommandGroup(replacing: .appInfo) {
            Button(L10n.gratisMacAbout) { navigation.open(.aboutApp) }
                .disabled(!isBrowsing)
        }

        CommandGroup(replacing: .appSettings) {
            Button(L10n.gratisMacSettings) { navigation.open(.settings) }
                .keyboardShortcut(",")
                .disabled(!isBrowsing)
        }

        CommandGroup(replacing: .help) {}

        CommandMenu(L10n.gratisMacGo) {
            Group {
                Button(L10n.home) { navigation.select(0) }
                    .keyboardShortcut("1")
                Button(L10n.media) { navigation.select(2) }
                    .keyboardShortcut("2")
                Button(L10n.search) { navigation.search() }
                    .keyboardShortcut("f")

                Divider()

                Button(L10n.gratisMacBack) { navigation.back() }
                    .keyboardShortcut("[")
            }
            .disabled(!isBrowsing)
        }

        CommandMenu(L10n.playback) {
            Group {
                Button(L10n.playAndPause) { player.playPause() }
                    .keyboardShortcut(.space, modifiers: [])
                Button(L10n.jumpForward) { player.jump(forward: true) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button(L10n.jumpBackward) { player.jump(forward: false) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button(L10n.gratisMacSkip) { player.skipSegment() }
                    .keyboardShortcut("s", modifiers: [])

                Divider()

                Button(L10n.nextItem) { player.playNext() }
                    .keyboardShortcut(.rightArrow)
                Button(L10n.previousItem) { player.playPrevious() }
                    .keyboardShortcut(.leftArrow)

                Divider()

                Button(L10n.gratisMacVolumeUp) { player.changeVolume(louder: true) }
                    .keyboardShortcut(.upArrow, modifiers: [])
                Button(L10n.gratisMacVolumeDown) { player.changeVolume(louder: false) }
                    .keyboardShortcut(.downArrow, modifiers: [])
                Button(L10n.gratisMacMute) { player.toggleMute() }
                    .keyboardShortcut("m", modifiers: [])
            }
            .disabled(!player.isShowing)

            Divider()

            Group {
                Button(L10n.gratisMacFaster) { player.changeRate(by: 0.25) }
                    .keyboardShortcut("]")
                Button(L10n.gratisMacSlower) { player.changeRate(by: -0.25) }
                    .keyboardShortcut("[", modifiers: [.command, .option])
                Button(L10n.gratisMacNormalSpeed) { player.setRate(1) }
                    .keyboardShortcut("\\")

                Divider()

                Button(L10n.gratisMacFill) { player.toggleFill() }
                    .keyboardShortcut("z", modifiers: [])
                Button(L10n.gratisMacFullScreen) { GratisMacAppKit.toggleFullScreen() }
                    .keyboardShortcut("f", modifiers: [])
                Button(L10n.gratisMacClosePlayer) { player.escape() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .disabled(!player.isShowing)
        }
    }
}
#endif
