//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if targetEnvironment(macCatalyst)
import SwiftUI

/// The one window of the Mac app: no title bar of its own, ink to the edges, and never too
/// small for the page.
struct GratisMacWindow: ViewModifier {

    private static let smallest = CGSize(width: 860, height: 560)

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            // The Mac's own button is a grey bezel. The pages are drawn for buttons that are only their label.
                .buttonStyle(.borderless)
                .foregroundStyle(Color.gratisText, Color.gratisMuted, Color.gratisFaint)
                .scrollContentBackground(.hidden)
                .background {
                    WindowReader()
                }
                #if DEBUG
                .onAppear {
                    GratisMacDebug.start()
                }
                #endif
    }

    private struct WindowReader: UIViewRepresentable {

        func makeUIView(context: Context) -> ReaderView {
            ReaderView()
        }

        func updateUIView(_ uiView: ReaderView, context: Context) {}
    }

    private final class ReaderView: UIView {

        override func didMoveToWindow() {
            super.didMoveToWindow()

            guard let window, let scene = window.windowScene else { return }

            window.backgroundColor = .gratisInk
            GratisMacPalette.darken(window)
            scene.title = GratisBrand.name
            scene.sizeRestrictions?.minimumSize = GratisMacWindow.smallest
            scene.titlebar?.titleVisibility = .hidden
            scene.titlebar?.separatorStyle = .none
        }

        override func layoutSubviews() {
            super.layoutSubviews()

            let isWide = bounds.width >= 1040

            if GratisMacToolbar.shared.layout.isWide != isWide {
                GratisMacToolbar.shared.layout.isWide = isWide
            }
        }
    }
}
#endif
