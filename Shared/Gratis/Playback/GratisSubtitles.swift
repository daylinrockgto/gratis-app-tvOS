//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import SwiftUI

/// Two things Gratis changes about subtitles in the player.
///
/// - Upstream draws the lines at the bottom of the screen at all times. With the controls up
///   a line sat under the progress bar and its times, dimmed by the shade behind the
///   controls. Now the lines move up above the controls while the controls are up, as they
///   do in Apple's player.
/// - Upstream keeps "on or off" and "which track" apart. Picking a track while subtitles were
///   off changed nothing on screen until On was picked too. Now picking a track turns
///   subtitles on.
enum GratisSubtitles {

    /// Whether the lines move above the controls. Apple TV only: the phone lays its controls out differently.
    static var liftsAboveControls: Bool {
        #if os(tvOS)
        true
        #else
        false
        #endif
    }

    /// Whether picking a track turns subtitles on.
    static let pickingATrackTurnsThemOn = true

    /// How far from the bottom of the screen the lines stop, as a share of its height.
    /// The progress bar alone reaches up to about 0.23 of the height, and the title above
    /// the full controls to about 0.29.
    static let bottomShareWithProgress: CGFloat = 0.25
    static let bottomShareWithControls: CGFloat = 0.31

    /// The margins for lines that have no position of their own, or nil for upstream's.
    /// The sides and the top repeat the player package's own 8 percent.
    static func insets(for presentation: VideoPlayer.ViewState.Presentation, in size: CGSize) -> EdgeInsets? {
        guard liftsAboveControls, size.width > 0, size.height > 0 else { return nil }

        let share: CGFloat

        switch presentation {
        case .hidden:
            return nil
        case .progress:
            share = bottomShareWithProgress
        case .controls, .supplement:
            share = bottomShareWithControls
        }

        let horizontal = max(24, size.width * 0.08)

        return EdgeInsets(
            top: max(24, size.height * 0.08),
            leading: horizontal,
            bottom: size.height * share,
            trailing: horizontal
        )
    }
}

extension EnvironmentValues {

    /// Margins for subtitle lines while the player's controls are up. Nil leaves upstream's.
    @Entry
    var gratisSubtitleInsets: EdgeInsets?
}

/// Tells the subtitle lines how much room the controls need. The player's view state is
/// missing where the lines are drawn outside the player, such as picture in picture.
struct GratisSubtitleLift: ViewModifier {

    @Environment(VideoPlayer.ViewState.self)
    private var viewState: VideoPlayer.ViewState?

    private var insets: EdgeInsets? {
        guard let viewState else { return nil }

        return GratisSubtitles.insets(for: viewState.presentation, in: viewState.layoutSize)
    }

    @ContentBuilder
    func body(content: Content) -> some View {
        content
            .environment(\.gratisSubtitleInsets, insets)
            .animation(.easeOut(duration: 0.2), value: insets)
    }
}

extension MediaPlayerItem {

    /// A track was picked in the subtitle menu. A real track turns subtitles on.
    func gratisPickedSubtitleTrack(index: Int) {
        guard GratisSubtitles.pickingATrackTurnsThemOn, index >= 0, !subtitlesEnabled else { return }

        setSubtitlesEnabled(true)
    }
}
