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
import Get
import JellyfinAPI

/// Reads from the server as the signed in user, so the server can be inspected
/// without taking the access token out of the app.
///
/// Launch a debug build with `-GratisDebugGET "<path>|<path>"`. Only `GET` is sent.
/// `{userId}` in a path becomes the signed in user's id. Each response is written to
/// `Library/Caches/GratisDebug/get-<n>.json` in the app's data container, and
/// `get-index.json` lists the paths with their results.
@MainActor
enum GratisDebugRequest {

    static var directory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let directory = caches.appendingPathComponent("GratisDebug", isDirectory: true)

        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        return directory
    }

    static func run() async {
        guard let argument = UserDefaults.standard.string(forKey: "GratisDebugGET"),
              let userSession = Container.shared.currentUserSession()
        else { return }

        let paths = argument.split(separator: "|").map {
            $0.trimmingCharacters(in: .whitespaces).replacing("{userId}", with: userSession.user.id)
        }

        var index: [[String: Any]] = []

        for (offset, path) in paths.enumerated() {
            let file = "get-\(offset).json"
            var entry: [String: Any] = ["path": path, "file": file]

            do {
                let response = try await userSession.client.send(request(for: path))

                try response.value.write(to: directory.appendingPathComponent(file))

                entry["status"] = response.statusCode
                entry["bytes"] = response.value.count
            } catch {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(file))

                entry["error"] = "\(error)"
            }

            index.append(entry)
        }

        write(["done": true, "requests": index], to: "get-index.json")
    }

    static func write(_ value: Any, to file: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]) else { return }

        try? data.write(to: directory.appendingPathComponent(file), options: .atomic)
    }

    private static func request(for path: String) -> Request<Data> {
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)

        let query: [(String, String?)]? = parts.count > 1
            ? parts[1].split(separator: "&").map { pair in
                let sides = pair.split(separator: "=", maxSplits: 1).map(String.init)

                return (sides[0], sides.count > 1 ? sides[1].removingPercentEncoding ?? sides[1] : nil)
            }
            : nil

        return Request(path: parts[0], method: .get, query: query)
    }
}
#endif
