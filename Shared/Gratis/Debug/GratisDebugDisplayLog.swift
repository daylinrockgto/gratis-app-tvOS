//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG && os(tvOS)
import AVKit
import Combine
import Logging
import UIKit

/// Logs the TV's display mode switches, and on `gratis.debug.displayLog` every change of the app's display request and
/// the screen's rate until the app quits. For checking that a reload keeps its request: see GratisReloadHandover.swift.
@MainActor
enum GratisDebugDisplayLog {

    static let commands = ["displayLog"]

    private static var observations: Set<AnyCancellable> = []
    private static var watch: Task<Void, Never>?
    private static let logger = Logger.swiftfin()

    static func start() {
        guard observations.isEmpty else { return }

        for (name, text) in [
            (Notification.Name.AVDisplayManagerModeSwitchStart, "start"),
            (Notification.Name.AVDisplayManagerModeSwitchEnd, "end"),
        ] {
            NotificationCenter.default
                .publisher(for: name)
                .sink { _ in
                    MainActor.assumeIsolated { noted(text) }
                }
                .store(in: &observations)
        }
    }

    static func handle(_: String) {
        guard watch == nil else { return }

        watch = Task { @MainActor in
            var last = ""

            while !Task.isCancelled {
                let now = request()

                if now != last {
                    logger.info("Smart Maximum (debug): display \(now)")
                    last = now
                }

                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    /// tvOS says whether a switch is in progress a moment after it posts, so it is read again.
    private static func noted(_ text: String) {
        logger.info("Smart Maximum (debug): display switch \(text), \(request())")

        for wait in [0.1, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                logger.info(
                    "Smart Maximum (debug): \(wait) s after display switch \(text), in progress \(GratisDisplaySwitch.isInProgress), \(request())"
                )
            }
        }
    }

    /// The display request in place and the screen's rate. The request has no public getters, so two are read by name.
    private static func request() -> String {
        let windows = UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)

        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return "no window" }

        let screen = "screen \(window.screen.maximumFramesPerSecond)"

        guard let criteria = window.avDisplayManager.preferredDisplayCriteria else { return "no request, \(screen)" }

        let values = ["refreshRate", "videoDynamicRange"].map { key in
            criteria.responds(to: Selector(key)) ? "\(criteria.value(forKey: key) ?? "none")" : "unknown"
        }

        return "request \(values.joined(separator: " Hz range ")), \(screen)"
    }
}
#endif
