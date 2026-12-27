//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import FactoryKit
import JellyfinAPI
import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect

// TODO: fix weird tvOS icon rendering
struct MainTabView: View {

    #if os(tvOS)
    @Default(.Customization.tabBarPlacement)
    private var tabBarPlacement
    #endif

    @InjectedObject(\.userSessionManager)
    private var userSessionManager

    @StateObject
    private var tabCoordinator: TabCoordinator
    // Gratis: leaves out the TV Shows tab on a server with no series.
    @StateObject
    private var gratisLibraryTabs = GratisLibraryTabs()

    init() {
        _tabCoordinator = StateObject(wrappedValue: Self.defaultTabCoordinator)
    }

    private static var defaultTabCoordinator: TabCoordinator {
        #if os(iOS)
        TabCoordinator {
            // Gratis: the television apps' home page, made for touch. See GratisPhoneHomeTab.swift.
            TabItem.gratisPhoneHome
            TabItem.search
            TabItem.media
        }
        #else
        TabCoordinator {
            // Gratis: the Apple TV home page draws the rows the Gratis server lists, on ink.
            TabItem.gratisHome

            TabItem.library(
                title: L10n.tvShowsCapitalized,
                systemName: "tv",
                filters: .init(itemTypes: [.series])
            )

            TabItem.library(
                title: L10n.movies,
                systemName: "film",
                filters: .init(itemTypes: [.movie])
            )

            TabItem.search
            TabItem.media
            TabItem.settings
        }
        #endif
    }

    private func routePendingDeepLink(_ deepLink: DeepLink?) {
        guard let deepLink else { return }

        Task { @MainActor in
            let route = deepLink.route()
            await tabCoordinator.route(to: route)
        }
    }

    @ContentBuilder
    private func tabRoot(_ tab: TabCoordinator.TabData) -> some View {
        NavigationInjectionView(coordinator: tab.coordinator) {
            tab.item
                .content
                .withViewContext(.isTabRoot)
                // Gratis: on the Mac the pages and the user are in the window's own bar. See GratisMacToolbar.swift.
                #if targetEnvironment(macCatalyst)
                .toolbarVisibility(.hidden, for: .tabBar)
                #elseif os(iOS)
                .if(tabCoordinator.tabs.first?.item.id == tab.item.id) { view in
                    view.topBarTrailing {
                        FirstTabSettingsBarButton()
                    }
                }
                #endif
        }
        .environmentObject(tabCoordinator)
        .environment(\.tabItemSelected, tab.publisher)
    }

    @ContentBuilder
    private func tabView() -> some View {
        TabView(selection: $tabCoordinator.selectedTabID) {
            ForEach(tabCoordinator.tabs.filter { gratisLibraryTabs.isShown($0.item) }, id: \.item.id) { tab in
                Tab(
                    value: tab.item.id,
                    role: tab.item.id == TabItem.search.id ? .search : nil
                ) {
                    #if os(tvOS)
                    GeometryReader { _ in
                        tabRoot(tab)
                    }
                    .trackingFrame(for: .tabView)
                    #else
                    tabRoot(tab)
                    #endif
                } label: {
                    Label(
                        tab.item.displayTitle,
                        systemImage: tab.item.systemImage
                    )
                    .symbolRenderingMode(.monochrome)
                }
            }
        }
    }

    @ContentBuilder
    private func tabContent() -> some View {
        #if os(tvOS)
        switch tabBarPlacement {
        case .sidebar:
            tabView()
                .tabViewStyle(.sidebarAdaptable)

        case .tabBar:
            tabView()
                .tabViewStyle(.tabBarOnly)
        }
        #else
        // Gratis: the tabs stay on top on an iPad, as on the television apps. Upstream's side menu opens by itself
        // when the iPad is turned and takes a fifth of the page.
        tabView()
            .tabViewStyle(.tabBarOnly)
            #if targetEnvironment(macCatalyst)
            .overlay(alignment: .top) { GratisMacBarShade() }
            #endif
        #endif
    }

    @ContentBuilder
    var body: some View {
        tabContent()
            .task { await gratisLibraryTabs.refresh() }
            .onChange(of: userSessionManager.pendingDeepLink) {
                routePendingDeepLink(userSessionManager.consumePendingDeepLink())
            }
            .onReceive(userSessionManager.routePublisher) { route in
                Task { @MainActor in
                    await tabCoordinator.route(to: route)
                }
            }
            #if os(tvOS)
            .background(alignment: .top) {
                FocusedPosterCinematicBackgroundView()
            }
            #endif
            #if targetEnvironment(macCatalyst)
            // Gratis: the menu bar opens pages in these tabs.
            .onAppear {
                GratisMacNavigation.shared.register(tabCoordinator)
            }
            #endif
            #if DEBUG
            // Gratis: a debug launch with `-GratisDebugScreen <name>` opens that screen by itself.
            .task {
                await GratisDebugScreen.open(in: tabCoordinator)
            }
            #endif
    }
}

#if os(iOS)
private struct FirstTabSettingsBarButton: View {

    @Injected(\.currentUserSession)
    private var userSession

    @Router
    private var router

    @ContentBuilder
    var body: some View {
        if router.isRootOfPath,
           let userSession {
            SettingsBarButton(userSession: userSession) {
                router.route(to: .settings)
            }
        }
    }
}
#endif
