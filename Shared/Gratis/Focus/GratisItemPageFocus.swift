//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// A title's page opens with focus on Play, every time.
///
/// The page asks for that itself, once, as the Play button appears. On Apple TV the
/// focus engine can pick another button first, often a genre chip under the
/// description, because the request arrives before the button can take focus. Then
/// Select opens a list of that genre, not the title.
///
/// So when the page's content shows, Play is asked for again, a few times over the
/// first second, until it has focus. After that nothing more is asked, and the
/// viewer moves focus as they like. A page with no Play button is left alone.
private struct GratisStartsOnPlay: ViewModifier {

    /// How many times Play is asked for, and how far apart.
    private static let tries = 8
    private static let gap: Duration = .milliseconds(120)

    @ObservedObject
    var coordinator: FocusCoordinator

    let isContentShown: Bool
    let play: String

    @State
    private var task: Task<Void, Never>?

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .onChange(of: isContentShown, initial: true) { _, isShown in
                task?.cancel()

                guard isShown else { return }

                task = Task { @MainActor in
                    for _ in 0 ..< Self.tries {
                        try? await Task.sleep(for: Self.gap)

                        guard !Task.isCancelled, !coordinator.focusedIDs.contains(play) else { return }

                        coordinator.focus(play)
                    }
                }
            }
            .onDisappear {
                task?.cancel()
            }
    }
}

extension View {

    /// See `GratisStartsOnPlay`. Does nothing off Apple TV, where there is no focus to place.
    @ContentBuilder
    func gratisStartsOnPlay(
        _ coordinator: FocusCoordinator,
        isContentShown: Bool,
        play: String
    ) -> some View {
        #if os(tvOS)
        modifier(GratisStartsOnPlay(coordinator: coordinator, isContentShown: isContentShown, play: play))
        #else
        self
        #endif
    }
}
