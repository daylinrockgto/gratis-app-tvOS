//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import FactoryKit
import SwiftUI
import UIKit

/// The bar at the top of the window: the Gratis mark and maker line, the pages, and the user.
///
/// A tab view on the Mac puts the Mac's own grey switch there. This is a toolbar of the window too, so its buttons
/// take clicks and its empty places move the window, but what stands in it is drawn by Gratis.
@MainActor
final class GratisMacToolbar: NSObject {

    static let shared = GratisMacToolbar()

    private static let brand = NSToolbarItem.Identifier("gratis.brand")
    private static let pages = NSToolbarItem.Identifier("gratis.pages")
    private static let user = NSToolbarItem.Identifier("gratis.user")

    private var tabs: TabCoordinator?
    private var hosts: [String: UIViewController] = [:]
    private weak var scene: UIWindowScene?

    /// The website shows the maker line where the window is wide enough for it.
    let layout = GratisMacToolbarLayout()
    private var brandWidth: NSLayoutConstraint?

    /// Without its line the mark takes less of the bar, which keeps the pages in the middle.
    func setWide(_ isWide: Bool) {
        guard layout.isWide != isWide else { return }

        layout.isWide = isWide
        brandWidth?.constant = Self.brandWidth(isWide: isWide)
    }

    private static func brandWidth(isWide: Bool) -> CGFloat {
        isWide ? 250 : 40
    }

    func install(_ tabs: TabCoordinator, in scene: UIWindowScene?) {
        guard let scene, let titlebar = scene.titlebar else { return }

        self.tabs = tabs
        self.scene = scene
        hosts = [:]

        let toolbar = NSToolbar(identifier: "gratis")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = [Self.pages]

        titlebar.toolbar = toolbar
        titlebar.toolbarStyle = .unified
        titlebar.titleVisibility = .hidden
        titlebar.separatorStyle = .none
    }

    /// The pages before sign in have no bar.
    func remove() {
        scene?.titlebar?.toolbar = nil
        tabs = nil
        hosts = [:]
    }

    private func item(_ identifier: NSToolbarItem.Identifier, size: CGSize, @ContentBuilder content: () -> some View) -> NSToolbarItem {
        let host = UIHostingController(rootView: AnyView(content().environment(\.colorScheme, .dark)))
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        let width = host.view.widthAnchor.constraint(equalToConstant: size.width)

        if identifier == Self.brand {
            brandWidth = width
        }

        NSLayoutConstraint.activate([
            width,
            host.view.heightAnchor.constraint(equalToConstant: size.height),
        ])
        hosts[identifier.rawValue] = host

        let item = NSUIViewToolbarItem(itemIdentifier: identifier, uiView: host.view)
        item.isBordered = false
        item.visibilityPriority = .high
        return item
    }
}

#if DEBUG
extension GratisMacToolbar {

    /// The items and where they are in the window, from its top left, for the pictures of `GratisMacDebug`.
    var debugItems: [(view: UIView, frame: CGRect)] {
        guard let window = GratisMacAppKit.window,
              let height = (window.value(forKey: "frame") as? CGRect)?.height,
              let toolbar = window.value(forKey: "toolbar") as? NSObject,
              let items = toolbar.value(forKey: "items") as? [NSObject] else { return [] }

        return items.compactMap { item in
            guard let host = hosts.first(where: { $0.key == item.value(forKey: "itemIdentifier") as? String })?.value,
                  let view = item.value(forKey: "view") as? NSObject else { return nil }

            typealias Convert = @convention(c) (NSObject, Selector, CGRect, NSObject?) -> CGRect
            let selector = NSSelectorFromString("convertRect:toView:")
            let bounds = view.value(forKey: "bounds") as? CGRect ?? .zero
            let frame = unsafeBitCast(view.method(for: selector), to: Convert.self)(view, selector, bounds, nil)

            return (host.view, CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height))
        }
    }
}
#endif

extension GratisMacToolbar: NSToolbarDelegate {

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.brand, .flexibleSpace, Self.pages, .flexibleSpace, Self.user]
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let tabs else { return nil }

        switch itemIdentifier {
        case Self.brand:
            return item(itemIdentifier, size: CGSize(width: Self.brandWidth(isWide: layout.isWide), height: 36)) {
                GratisMacToolbarBrand(layout: layout)
            }

        case Self.pages:
            return item(itemIdentifier, size: CGSize(width: 300, height: 36)) {
                GratisMacToolbarPages(tabs: tabs)
            }

        case Self.user:
            return item(itemIdentifier, size: CGSize(width: 40, height: 36)) {
                GratisMacToolbarUser()
            }

        default:
            return nil
        }
    }
}

@MainActor
@Observable
final class GratisMacToolbarLayout {

    var isWide = true
}

private struct GratisMacToolbarBrand: View {

    let layout: GratisMacToolbarLayout

    @ContentBuilder
    var body: some View {
        HStack(spacing: 12) {
            Image(.gratisMark)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 28, height: 28)
                .shadow(color: Color.gratisAcid.opacity(0.28), radius: 6)

            if layout.isWide {
                Text(verbatim: GratisBrand.makerLine)
                    .textCase(.uppercase)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Color.gratisMuted)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: GratisBrand.name))
    }
}

private struct GratisMacToolbarPages: View {

    @ObservedObject
    var tabs: TabCoordinator

    @ContentBuilder
    var body: some View {
        HStack(spacing: 4) {
            ForEach(GratisMacNavigation.pageOrder, id: \.self) { index in
                if tabs.tabs.indices.contains(index) {
                    let tab = tabs.tabs[index]

                    Page(title: tab.item.displayTitle, isSelected: tabs.selectedTabID == tab.item.id) {
                        tabs.selectedTabID = tab.item.id
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private struct Page: View {

        @State
        private var isUnderPointer = false

        let title: String
        let isSelected: Bool
        let action: () -> Void

        private var color: Color {
            if isSelected {
                .gratisAcid
            } else {
                isUnderPointer ? .gratisText : .gratisMuted
            }
        }

        private var fill: Color {
            if isSelected {
                .gratisAcid.opacity(0.16)
            } else {
                isUnderPointer ? .gratisAcid.opacity(0.06) : .clear
            }
        }

        @ContentBuilder
        var body: some View {
            Button(action: action) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 18)
                    .frame(height: 32)
                    .background(fill, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .onHover { isUnderPointer = $0 }
            .animation(.easeOut(duration: 0.18), value: isUnderPointer)
            .animation(.easeOut(duration: 0.18), value: isSelected)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

private struct GratisMacToolbarUser: View {

    @State
    private var isUnderPointer = false

    @Injected(\.currentUserSession)
    private var userSession

    @ContentBuilder
    var body: some View {
        if let userSession {
            Button {
                GratisMacNavigation.shared.open(.settings)
            } label: {
                UserProfileImage(
                    userID: userSession.user.id,
                    source: userSession.userData.profileImageSource(client: userSession.client),
                    pipeline: .Swiftfin.local
                )
                .frame(width: 30, height: 30)
                .padding(2)
                .overlay {
                    Circle()
                        .strokeBorder(isUnderPointer ? Color.gratisAcid : Color.gratisEdge, lineWidth: isUnderPointer ? 2 : 1)
                }
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .onHover { isUnderPointer = $0 }
            .animation(.easeOut(duration: 0.18), value: isUnderPointer)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .accessibilityLabel(L10n.settings)
            .help(L10n.settings)
        }
    }
}
#endif
