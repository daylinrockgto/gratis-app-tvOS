//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Foundation
import Logging

/// Keeps access tokens out of the app's own log lines before the log store keeps them.
///
/// `GratisLogPrivacy` covers what the network logger stores. The app's own log lines are a second way in: the
/// server socket logs the address it connected to, and that address carries the token in its `api_key` query
/// item. This handler sits in front of the store's handler and replaces a token in a line's text or metadata
/// with `<private>`, the same word the network logger uses.
struct GratisRedactingLogHandler: LogHandler {

    private var wrapped: any LogHandler

    init(_ wrapped: any LogHandler) {
        self.wrapped = wrapped
    }

    var logLevel: Logger.Level {
        get { wrapped.logLevel }
        set { wrapped.logLevel = newValue }
    }

    var metadata: Logger.Metadata {
        get { wrapped.metadata }
        set { wrapped.metadata = newValue }
    }

    var metadataProvider: Logger.MetadataProvider? {
        get { wrapped.metadataProvider }
        set { wrapped.metadataProvider = newValue }
    }

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { wrapped[metadataKey: key] }
        set { wrapped[metadataKey: key] = newValue }
    }

    func log(event: LogEvent) {
        var event = event
        let message = event.message.description
        let redactedMessage = GratisLogPrivacy.redact(message)

        if redactedMessage != message {
            event.message = Logger.Message(stringLiteral: redactedMessage)
        }

        event.metadata = event.metadata?.mapValues(Self.redact)
        wrapped.log(event: event)
    }

    private static func redact(_ value: Logger.Metadata.Value) -> Logger.Metadata.Value {
        switch value {
        case let .string(string):
            .string(GratisLogPrivacy.redact(string))

        case let .stringConvertible(convertible):
            GratisLogPrivacy.mayHoldToken(convertible.description) ?
                .string(GratisLogPrivacy.redact(convertible.description)) : value

        case let .array(values):
            .array(values.map(redact))

        case let .dictionary(values):
            .dictionary(values.mapValues(redact))
        }
    }
}
