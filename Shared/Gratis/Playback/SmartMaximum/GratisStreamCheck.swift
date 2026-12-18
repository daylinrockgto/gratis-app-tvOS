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
enum GratisStreamCheck {

    static func note(url: URL, mediaSource: MediaSourceInfo, client: JellyfinClient) {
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
