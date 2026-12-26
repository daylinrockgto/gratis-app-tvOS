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

/// The titles for the home page banner.
struct GratisSpotlight {

    let userID: String
    let serverID: String
    let fetchedAt: Date

    /// The ids in the order the server listed them, repeats removed, at most fifteen.
    let listedIDs: [String]

    /// The titles to draw, in the listed order. A title with no backdrop is left out.
    let items: [BaseItemDto]
}

/// Reads the server's Gratis Spotlight list, the same list the web banner uses.
///
/// The server publishes the list as a plain text file of item ids and shuffles it on
/// every request. So it is read once and kept while the app runs, and the banner
/// does not reorder itself under the viewer. With no list there is no banner.
///
/// The home page never waits for the list. It is read in the background and the
/// page takes it only if it is here when the rows arrive.
///
/// Only `GET` is sent. Nothing here changes the server.
@MainActor
final class GratisSpotlightStore {

    static let shared = GratisSpotlightStore()

    /// A read that has not finished in this long is given up.
    static let budget: TimeInterval = 12
    /// A failed read is not tried again sooner than this, for the same signed-in session.
    static let retryInterval: TimeInterval = 60
    static let maxTitles = 15

    private final class FetchBox {

        var spotlight: GratisSpotlight?
        var failure: String?
    }

    private(set) var spotlight: GratisSpotlight?
    private(set) var lastAttempt: Date?
    private(set) var lastAttemptSeconds: TimeInterval?
    private(set) var lastFailure: String?

    private var reading: Task<Void, Never>?

    /// The session the last read was for. A new sign-in is a new session: its banner is read at once, so a
    /// read that failed because the old sign-in had ended does not leave the new home without a banner.
    private weak var lastAttemptSession: UserSession?

    private init() {}

    private func holds(_ spotlight: GratisSpotlight, for userSession: UserSession) -> Bool {
        spotlight.userID == userSession.user.id
            && spotlight.serverID == userSession.server.id
            && spotlight.items.isNotEmpty
    }

    /// The banner titles for this account if they have arrived. It never waits.
    func arrived(for userSession: UserSession) -> GratisSpotlight? {
        spotlight.flatMap { holds($0, for: userSession) ? $0 : nil }
    }

    /// Starts reading the list in the background, unless it is held already or is
    /// being read. It does not wait for the answer.
    func prepare(for userSession: UserSession) {
        guard arrived(for: userSession) == nil else { return }

        if lastAttemptSession === userSession {
            guard reading == nil else { return }

            if let lastAttempt, Date.now.timeIntervalSince(lastAttempt) < Self.retryInterval {
                return
            }
        } else {
            // A read still going for another session is no use to this one.
            reading?.cancel()
        }

        spotlight = nil
        lastAttempt = .now
        lastAttemptSession = userSession

        reading = Task { [weak self] in
            await self?.read(userSession: userSession)

            // A read for an earlier session must not clear the handle of the current one.
            if self?.lastAttemptSession === userSession {
                self?.reading = nil
            }
        }
    }

    /// Waits for a read that is under way, but no longer than this.
    ///
    /// Only iPhone and iPad wait. Their page is drawn once its rows are here, and a list that came a moment
    /// after them would leave the page without its banner for as long as that set of rows is held.
    func settle(within seconds: TimeInterval) async {
        let deadline = Date.now.addingTimeInterval(seconds)

        while reading != nil, Date.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func read(userSession: UserSession) async {
        let start = Date.now
        let box = FetchBox()

        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                #if DEBUG
                if GratisHomeDebugSwitches.spotlightSlow {
                    // Stands in for a list that does not arrive. Nothing is sent.
                    try? await Task.sleep(for: .seconds(Self.budget * 3))
                    return
                }

                if GratisHomeDebugSwitches.spotlightLate {
                    // Stands in for a list that arrives after the rows.
                    try? await Task.sleep(for: .seconds(GratisHomeDebugSwitches.spotlightLateSeconds))
                }
                #endif

                do {
                    let fetched = try await self.load(userSession: userSession)

                    if !Task.isCancelled {
                        box.spotlight = fetched
                    }
                } catch {
                    if !Task.isCancelled {
                        box.failure = "\(type(of: error))"
                    }
                }
            }

            group.addTask {
                try? await Task.sleep(for: .seconds(Self.budget))
            }

            await group.next()
            group.cancelAll()
        }

        // Only the read for the current session keeps its answer.
        guard lastAttemptSession === userSession else { return }

        lastAttemptSeconds = Date.now.timeIntervalSince(start)

        guard let fetched = box.spotlight else {
            lastFailure = box.failure ?? "no answer in \(Int(Self.budget)) seconds"
            Logger.swiftfin().warning("Gratis home: no spotlight list, the banner is left out")

            return
        }

        lastFailure = nil
        spotlight = fetched
    }

    /// The item ids in a spotlight file. Any line that is not an id is skipped, so
    /// the heading line and blank lines do no harm.
    static func ids(in text: String) -> [String] {
        var seen = Set<String>()

        let ids = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces).replacing("-", with: "").lowercased() }
            .filter { $0.count == 32 && $0.allSatisfy(\.isHexDigit) }
            .filter { seen.insert($0).inserted }

        return Array(ids.prefix(maxTitles))
    }

    private func load(userSession: UserSession) async throws -> GratisSpotlight {
        #if DEBUG
        if GratisHomeDebugSwitches.spotlightOff {
            // Stands in for a server with no list. Nothing is sent.
            throw URLError(.fileDoesNotExist)
        }
        #endif

        let listRequest = Request<Data>(path: "/web/avatars/list.txt", method: .get)
        let list = try await userSession.client.send(listRequest)
        let ids = Self.ids(in: String(decoding: list.value, as: UTF8.self))

        var items: [BaseItemDto] = []

        if ids.isNotEmpty {
            var parameters = Paths.GetItemsParameters()
            parameters.enableImageTypes = [.backdrop, .logo, .primary]
            parameters.fields = [.overview, .genres]
            parameters.ids = ids
            parameters.userID = userSession.user.id

            let response = try await userSession.client.send(Paths.getItems(parameters: parameters))
            let found = response.value.items ?? []

            // The list's order is kept, not the order of the answer.
            items = ids
                .compactMap { id in
                    found.first { $0.id?.replacing("-", with: "").lowercased() == id }
                }
                .filter { $0.backdropImageTags?.isNotEmpty == true }
        }

        return GratisSpotlight(
            userID: userSession.user.id,
            serverID: userSession.server.id,
            fetchedAt: .now,
            listedIDs: ids,
            items: items
        )
    }
}
