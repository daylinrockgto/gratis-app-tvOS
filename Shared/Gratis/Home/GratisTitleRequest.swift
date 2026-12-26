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

/// A title that is not on the server yet and can be asked for. It is not a library item. It has no page and
/// nothing to play, so its card opens a question instead.
struct GratisRequestTitle: Hashable, Identifiable {

    enum Kind: String {

        case movie
        case show = "tv"
    }

    let kind: Kind
    let tmdbID: Int
    let name: String
    let year: Int?
    let overview: String?
    let posterURL: URL?
    /// Somebody asked for it already. Only a search says so, the home rows leave these out.
    let isRequested: Bool

    /// The server sends these titles with an id of zeros, so the id is made from what tells them apart.
    var id: String {
        "gratis-request-\(kind.rawValue)-\(tmdbID)"
    }

    /// The name with the year after it, as in the question.
    var nameWithYear: String {
        year.map { "\(name) (\($0))" } ?? name
    }

    /// Nil for anything the server has not marked as a title to ask for.
    init?(item: BaseItemDto) {
        guard let tmdbID = item.providerIDs?["Jellyseerr"].flatMap({ Int($0) }),
              tmdbID > 0,
              let kind = item.sourceType.flatMap(Kind.init),
              let name = item.name,
              name.isNotEmpty,
              // A search also names titles that are here already. Those have a page of their own.
              item.providerIDs?["GratisState"] != "available"
        else { return nil }

        self.kind = kind
        self.tmdbID = tmdbID
        self.name = name
        self.year = item.premiereDate.map { Calendar(identifier: .gregorian).component(.year, from: $0) }
        self.overview = item.overview.flatMap { $0.isEmpty ? nil : $0 }
        self.posterURL = item.providerIDs?["JellyseerrPoster"]
            .flatMap { URL(string: $0) }
            .flatMap { $0.scheme == "https" ? $0 : nil }
        self.isRequested = item.providerIDs?["GratisState"] == "requested"
    }
}

/// Asks the server for a title, as the Gratis Android TV app does. The server files it under the signed-in
/// account and it waits for approval like any other request.
///
/// This is the one thing on the home page and in search that changes something on the server. It is sent only when the
/// viewer presses Request.
@MainActor
enum GratisTitleRequest {

    /// What the server said, in plain words.
    struct Answer: Equatable {

        let isAccepted: Bool
        let message: String
    }

    private struct Payload: Encodable {

        let mediaType: String
        let mediaID: Int

        enum CodingKeys: String, CodingKey {

            case mediaType = "MediaType"
            case mediaID = "MediaId"
        }
    }

    static let budget: TimeInterval = 30

    static func send(_ title: GratisRequestTitle, userSession: UserSession) async -> Answer {
        #if DEBUG
        // `-GratisDebugRequestAnswer accepted` or `refused` gives that answer after a second and sends nothing.
        // A request that goes through is a real one, so no real title is safe to test with.
        if let debugAnswer = UserDefaults.standard.string(forKey: "GratisDebugRequestAnswer") {
            try? await Task.sleep(for: .seconds(1))

            return debugAnswer == "accepted"
                ? Answer(isAccepted: true, message: L10n.gratisRequestSent)
                : Answer(isAccepted: false, message: L10n.gratisRequestFailed)
        }
        #endif

        var request = Request<Data>(
            path: "/HomeScreen/DiscoverRequest",
            method: .post,
            body: Payload(mediaType: title.kind.rawValue, mediaID: title.tmdbID)
        )
        request.headers = ["Accept": "application/json"]

        do {
            let sent = request
            let data = try await withThrowingTaskGroup(of: Data.self) { group in
                group.addTask {
                    try await userSession.client.send(sent).value
                }
                group.addTask {
                    try await Task.sleep(for: .seconds(budget))
                    throw URLError(.timedOut)
                }

                defer { group.cancelAll() }

                return try await group.next() ?? Data()
            }

            return answer(from: data)
        } catch {
            Logger.swiftfin().warning("Gratis home: a request did not go through. \(type(of: error))")

            return Answer(isAccepted: false, message: L10n.gratisRequestFailed)
        }
    }

    /// A refusal has a list of errors and a message. A request that was taken has no errors, and the message
    /// is optional.
    static func answer(from data: Data) -> Answer {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return Answer(isAccepted: false, message: L10n.gratisRequestFailed)
        }

        let errors = object["errors"] as? [Any] ?? []
        let message = (object["message"] as? String).flatMap { $0.isEmpty ? nil : $0 }

        return Answer(
            isAccepted: errors.isEmpty,
            message: message ?? (errors.isEmpty ? L10n.gratisRequestSent : L10n.gratisRequestFailed)
        )
    }
}
