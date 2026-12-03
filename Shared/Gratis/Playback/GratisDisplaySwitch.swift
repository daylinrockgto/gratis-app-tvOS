//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import Foundation

#if os(tvOS)
import AVKit
import UIKit
#endif

/// Whether tvOS is changing the TV's display mode to match the video.
///
/// The MPV player holds the picture on one frame while the TV changes mode, and its engine
/// still reports playing. Upstream's native player sets `isWaitingForDisplay` for that hold.
/// The MPV player did not, so the app said it was playing while the position stood still.
@MainActor
enum GratisDisplaySwitch {

    static var isInProgress: Bool {
        #if os(tvOS)
        UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.avDisplayManager.isDisplayModeSwitchInProgress }
        #else
        false
        #endif
    }

    /// Calls back when a display mode switch starts or ends.
    static func observe(_ onChange: @escaping @MainActor () -> Void) -> AnyCancellable {
        #if os(tvOS)
        NotificationCenter.default
            .publisher(for: .AVDisplayManagerModeSwitchStart)
            .merge(with: NotificationCenter.default.publisher(for: .AVDisplayManagerModeSwitchEnd))
            .receive(on: RunLoop.main)
            .sink { _ in
                MainActor.assumeIsolated { onChange() }
            }
        #else
        AnyCancellable {}
        #endif
    }
}
