//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Network

/// The kind of link the device is on, from Network's path monitor, for Smart Maximum's log lines: each speed test,
/// rebuffer, step down and first frame says whether it happened on Ethernet or Wi-Fi. Nothing on the Mac can read this
/// from the Apple TV, so the app's own log is the record. The monitor starts the first time the link is read or
/// `start()` is called, and reading it never waits: before the monitor's first answer it says "link unknown".
enum GratisNetworkLink {

    private static let monitor = Monitor()

    /// Starts the monitor early, so the first log line that reads it has an answer.
    static func start() {
        _ = monitor
    }

    /// "Ethernet", "Wi-Fi", "cellular", "other link", "no network" or "link unknown".
    static var name: String {
        monitor.name
    }

    /// True when Low Data Mode is on for the network in use. Before the monitor's first answer it says no.
    static var isConstrained: Bool {
        monitor.isConstrained
    }

    private final class Monitor: @unchecked Sendable {

        private let pathMonitor = NWPathMonitor()
        private let lock = NSLock()
        private var current = "link unknown"
        private var constrained = false

        init() {
            pathMonitor.pathUpdateHandler = { [weak self] path in
                self?.update(path)
            }
            pathMonitor.start(queue: DispatchQueue(label: "gratis.network-link", qos: .utility))
        }

        var name: String {
            lock.withLock { current }
        }

        var isConstrained: Bool {
            lock.withLock { constrained }
        }

        private func update(_ path: NWPath) {
            let name: String = if path.status != .satisfied {
                "no network"
            } else if path.usesInterfaceType(.wiredEthernet) {
                "Ethernet"
            } else if path.usesInterfaceType(.wifi) {
                "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                "cellular"
            } else {
                "other link"
            }

            lock.withLock {
                current = name
                constrained = path.isConstrained
            }
        }
    }
}
