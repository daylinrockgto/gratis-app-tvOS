//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Get
import JellyfinAPI
import Logging

/// Says in the app's log what kind of stream each resolve produced, so a test can read it back from the device.
/// Debug builds also read a transcode's master playlist and log its CODECS attributes, so a test can confirm that a
/// transcode arrives as HEVC (`hvc1`). Never logs the address: it carries the session's credentials.
///
/// Debug builds only: the launch argument `-GratisDebugStreamBase http://<host>:<port>` sends the stream, and nothing
/// else, to that address instead of the server's, with the same path and query. A relay on the Mac forwards it to the
/// server and can slow it down, so a test can make playback stall for real without changing the server, the network
/// or any tvOS setting. Sign-in, the library and the playback reports still go to the server itself.
enum GratisStreamCheck {

    /// Logs the kind of stream and returns the address the player should use: `url`, or in a debug build with
    /// `-GratisDebugStreamBase`, `url` on the relay.
    static func route(_ url: URL, mediaSource: MediaSourceInfo, client: JellyfinClient) -> URL {
        note(url: url, mediaSource: mediaSource, client: client)

        #if DEBUG
        if let relayed = relayed(url) {
            Logger.swiftfin().notice("Smart Maximum (debug): stream sent through the relay")
            return relayed
        }
        #endif

        return url
    }

    #if DEBUG
    /// `url` with the scheme, host and port of `-GratisDebugStreamBase`, or nil when it is not set.
    static func relayed(_ url: URL) -> URL? {
        guard let base = UserDefaults.standard.string(forKey: "GratisDebugStreamBase"),
              let relay = URLComponents(string: base),
              relay.host != nil,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }

        components.scheme = relay.scheme
        components.host = relay.host
        components.port = relay.port

        return components.url
    }
    #endif

    private static func note(url: URL, mediaSource: MediaSourceInfo, client: JellyfinClient) {
        let logger = Logger.swiftfin()
        let isTranscode = mediaSource.transcodingURL != nil

        if isTranscode {
            let container = mediaSource.transcodingContainer ?? "unknown"
            let subProtocol = mediaSource.transcodingSubProtocol?.rawValue ?? "unknown"
            logger.info("Smart Maximum: stream is a transcode (\(subProtocol), \(container))")
        } else {
            logger.info("Smart Maximum: stream is the file as it is")
        }

        #if DEBUG
        guard isTranscode, url.pathExtension.lowercased() == "m3u8" else { return }

        Task.detached(priority: .utility) {
            do {
                let response = try await client.data(for: Request<Data>(url: url))
                let text = String(decoding: response.data, as: UTF8.self)
                let codecs = codecsAttributes(in: text)
                logger.notice("Smart Maximum (debug): master playlist CODECS \(codecs.isEmpty ? "none" : codecs.joined(separator: " | "))")
            } catch {
                logger.notice("Smart Maximum (debug): master playlist not read: \(type(of: error))")
            }
        }
        #endif
    }

    /// The values of every `CODECS="..."` attribute in a playlist, in order.
    static func codecsAttributes(in playlist: String) -> [String] {
        var values: [String] = []
        var rest = playlist[...]

        while let range = rest.range(of: "CODECS=\"") {
            let after = rest[range.upperBound...]
            guard let end = after.firstIndex(of: "\"") else { break }

            values.append(String(after[..<end]))
            rest = after[after.index(after: end)...]
        }

        return values
    }
}
