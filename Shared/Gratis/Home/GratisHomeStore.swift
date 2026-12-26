//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import FactoryKit
import Foundation
import Get
import JellyfinAPI
import Logging
import UIKit

/// Fetches the home page rows from the server's Home Screen Sections plugin and
/// holds one fetched set for a while.
///
/// The server picks some rows again on every request, and a row reads its cards
/// again whenever the library changes. Asking the server each time would reshuffle
/// the page under the viewer. So one set is kept for `holdDuration` and handed to
/// every read and every rebuild in that time, as the Gratis Android TV app does.
///
/// Only `GET` is sent. Nothing here changes the server. Asking for a title is in `GratisTitleRequest`.
@MainActor
final class GratisHomeStore {

    static let shared = GratisHomeStore()

    /// The whole fetch has this long. After that the stock home is drawn.
    static let budget: TimeInterval = 20
    /// How long one fetched set of rows is kept.
    static let defaultHoldDuration: TimeInterval = 30 * 60
    static let pageSize = 20
    static let maxPages = 5

    private enum FetchResult {

        case rows(GratisHomeSnapshot)
        case pluginOff
        case unavailable(String)
    }

    /// Filled in by the requests of one fetch, which run side by side.
    private final class RowResults {

        var patches: [String: [ItemPatch]] = [:]
        var requests: [String: [GratisRequestTitle]] = [:]
        var failedKeys: [String] = []
    }

    /// Holds the answer of a fetch that may be cut short by the budget.
    private final class FetchBox {

        var result: FetchResult?
    }

    /// Asks the home page to rebuild, because the held rows are too old.
    let staleRequests = PassthroughSubject<ContentGroupRefreshRequest, Never>()

    private(set) var snapshot: GratisHomeSnapshot?
    private(set) var source: GratisHomeSource = .none
    private(set) var lastAttempt: Date?
    private(set) var lastAttemptSeconds: TimeInterval?
    private(set) var lastFailure: String?

    /// Whether the set of rows on screen has the banner. Settled once for each set.
    private(set) var bannerChoice: (fetchedAt: Date, spotlight: GratisSpotlight?)?
    private var bannerJoinedAt: Date?

    /// Sections whose cards have been handed to a row once, watch data included.
    private var deliveredKeys: Set<String> = []
    private var lastStaleRequest: Date?
    /// The viewer asked for fresh rows, so the held set is not used however young it is.
    private var isExpired = false
    /// Titles asked for since the app started. They leave their row at once, on every rebuild too.
    private var requestedIDs: Set<GratisRequestTitle.ID> = []
    private var foregroundObserver: NSObjectProtocol?

    #if DEBUG
    /// What the provider last handed to the home page, for the debug report.
    private(set) var builtGroups: [any ContentGroup] = []
    private(set) var builtAt: Date?
    private(set) var buildCount = 0
    private(set) var rowReadCount = 0
    private(set) var lastRowRead: Date?
    private(set) var staleRequestCount = 0

    private(set) var focusNotes: [(Date, String)] = []

    func didBuild(_ groups: [any ContentGroup]) {
        builtGroups = groups
        builtAt = .now
        buildCount += 1
    }
    #endif

    /// Timed notes about focus and drawing on the home page, for the debug report.
    func noteFocus(_ event: String) {
        #if DEBUG
        focusNotes.append((.now, event))

        if focusNotes.count > 30 {
            focusNotes.removeFirst(focusNotes.count - 30)
        }
        #endif
    }

    private init() {
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.requestRebuildIfStale()
            }
        }

        watchPlayer()
    }

    /// Coming back from the player does not make the home page read its rows again,
    /// so the end of playback is watched here. That is when someone returns to the
    /// home page after a film, which is when old rows should be replaced.
    private func watchPlayer() {
        withObservationTracking {
            _ = Container.shared.mediaPlayerManager().currentSession
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }

                if Container.shared.mediaPlayerManager().currentSession == nil {
                    self.requestRebuildIfStale()
                }

                self.watchPlayer()
            }
        }
    }

    // MARK: - Hold

    var holdDuration: TimeInterval {
        #if DEBUG
        if GratisHomeDebugSwitches.shortHold {
            return 60
        }
        #endif

        return Self.defaultHoldDuration
    }

    /// A failed fetch is not tried again sooner than this.
    private var retryInterval: TimeInterval {
        min(60, holdDuration)
    }

    func isStale(_ snapshot: GratisHomeSnapshot) -> Bool {
        isExpired || Date.now.timeIntervalSince(snapshot.fetchedAt) >= holdDuration
    }

    private func holds(_ snapshot: GratisHomeSnapshot, for userSession: UserSession) -> Bool {
        snapshot.userID == userSession.user.id && snapshot.serverID == userSession.server.id
    }

    /// Asks for a rebuild when the held rows have passed their time.
    ///
    /// Called when a row reads its cards again, which happens when the home page
    /// comes back after more than a minute on another page, when playback ends and
    /// when the app returns to the foreground.
    func requestRebuildIfStale() {
        guard let snapshot, isStale(snapshot) else { return }

        let last = max(lastAttempt ?? .distantPast, lastStaleRequest ?? .distantPast)

        guard Date.now.timeIntervalSince(last) >= retryInterval else { return }

        lastStaleRequest = .now
        askForRebuild()
    }

    /// The viewer pulled the page down. The next build asks the server for a fresh set.
    func expire() {
        isExpired = true
        askForRebuild()
    }

    private func askForRebuild() {
        #if DEBUG
        staleRequestCount += 1
        #endif

        // A request made inside a refresh carries that refresh as its source and is
        // then ignored by the page that is refreshing. This one must be heard.
        ContentGroupRefreshRequest.$currentSource.withValue(nil) {
            staleRequests.send(ContentGroupRefreshRequest())
        }
    }

    // MARK: - Rows

    /// The rows to draw for this account, or nil when the stock home should be drawn.
    func currentSnapshot(for userSession: UserSession) async -> GratisHomeSnapshot? {
        let held = snapshot.flatMap { holds($0, for: userSession) ? $0 : nil }

        if let held, !isStale(held) {
            return held
        }

        let start = Date.now
        lastAttempt = start
        isExpired = false

        let result = await fetch(userSession: userSession)

        lastAttemptSeconds = Date.now.timeIntervalSince(start)

        switch result {
        case let .rows(fresh):
            // A refresh that brings nothing keeps the rows already on screen.
            if let held, fresh.rows.isEmpty {
                lastFailure = "refresh returned no rows"
                return held
            }

            snapshot = fresh
            deliveredKeys = []
            source = .server
            lastFailure = nil

            return fresh

        case .pluginOff:
            lastFailure = "plugin off"

            if let held {
                return held
            }

            snapshot = nil
            source = .pluginOff

            return nil

        case let .unavailable(reason):
            lastFailure = reason
            Logger.swiftfin().warning("Gratis home: server rows unavailable, \(reason)")

            if let held {
                return held
            }

            snapshot = nil
            source = .unavailable

            return nil
        }
    }

    // MARK: - Banner

    /// The banner titles to draw with a set of rows, or nil for no banner.
    ///
    /// The rows never wait for the spotlight list. If the list is here when a set
    /// of rows arrives, the banner is drawn with that set. If it is late, that set
    /// is drawn without a banner for as long as it is held, and the banner joins
    /// the next set. So a late list never moves the page under the viewer.
    func banner(for snapshot: GratisHomeSnapshot, arrived: GratisSpotlight?) -> GratisSpotlight? {
        if let bannerChoice, bannerChoice.fetchedAt == snapshot.fetchedAt {
            return bannerChoice.spotlight
        }

        let spotlight = arrived.flatMap { $0.items.isNotEmpty ? $0 : nil }

        if let bannerChoice, bannerChoice.spotlight == nil, spotlight != nil {
            bannerJoinedAt = .now
        }

        bannerChoice = (snapshot.fetchedAt, spotlight)

        return spotlight
    }

    /// True once, just after the banner joined a page that had been showing
    /// without one. The banner then takes focus on its first card, the way it has
    /// it when the page first appears. Without this, focus stays on a card the
    /// banner has pushed most of the way off the bottom of the screen.
    func takeBannerJoined() -> Bool {
        guard let joinedAt = bannerJoinedAt else { return false }

        bannerJoinedAt = nil

        return Date.now.timeIntervalSince(joinedAt) < 10
    }

    /// The cards for one row. The first read after a fetch carries the watch data
    /// that came with it. Later reads leave watch data alone.
    func patches(for key: String) -> [ItemPatch] {
        #if DEBUG
        rowReadCount += 1
        lastRowRead = .now
        #endif

        requestRebuildIfStale()

        guard let row = snapshot?.rows.first(where: { $0.section.key == key }) else { return [] }

        if deliveredKeys.insert(key).inserted {
            return row.patches
        }

        return row.patchesWithoutUserData
    }

    // MARK: - Requests

    /// The titles of a request row, without the ones asked for since the app started.
    func requests(for key: String) -> [GratisRequestTitle] {
        requestRebuildIfStale()

        return (snapshot?.rows.first { $0.section.key == key }?.requests ?? [])
            .filter { !requestedIDs.contains($0.id) }
    }

    func didRequest(_ title: GratisRequestTitle) {
        requestedIDs.insert(title.id)
    }

    // MARK: - Fetch

    private func fetch(userSession: UserSession) async -> FetchResult {
        #if DEBUG
        if GratisHomeDebugSwitches.pluginOff {
            return .pluginOff
        }
        #endif

        let box = FetchBox()

        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                #if DEBUG
                if GratisHomeDebugSwitches.slow {
                    // Stands in for a server that does not answer. Nothing is sent.
                    try? await Task.sleep(for: .seconds(Self.budget * 3))
                    return
                }

                if GratisHomeDebugSwitches.late {
                    // Stands in for a slow start. The rows are asked for after a wait.
                    try? await Task.sleep(for: .seconds(GratisHomeDebugSwitches.lateSeconds))
                }
                #endif

                do {
                    let result = try await self.load(userSession: userSession)

                    if !Task.isCancelled {
                        box.result = result
                    }
                } catch {
                    if !Task.isCancelled {
                        box.result = .unavailable("\(type(of: error))")
                    }
                }
            }

            group.addTask {
                try? await Task.sleep(for: .seconds(Self.budget))
            }

            await group.next()
            group.cancelAll()
        }

        return box.result ?? .unavailable("no answer in \(Int(Self.budget)) seconds")
    }

    private func load(userSession: UserSession) async throws -> FetchResult {
        let meta: [String: Any]

        do {
            meta = try await object(at: "/HomeScreen/Meta", userSession: userSession)
        } catch let APIError.unacceptableStatusCode(code) where code == 404 {
            // A server without the home screen plugin, such as a plain Jellyfin server.
            // Its stock rows are drawn, as when the plugin is off. This is what the server
            // offers, not which server it is.
            return .pluginOff
        }

        guard meta["Enabled"] as? Bool == true else { return .pluginOff }

        // A fresh page hash asks the server for a fresh pick of rows.
        let pageHash = UUID().uuidString.lowercased()
        var listed: [[String: Any]] = []

        for page in 1 ... Self.maxPages {
            var query: [(String, String?)] = [
                ("userId", userSession.user.id),
                ("pageHash", pageHash),
                ("page", "\(page)"),
                ("numResultsPerPage", "\(Self.pageSize)"),
            ]

            #if os(iOS)
            // Says this app can draw the request rows. Without it the server leaves them out.
            query.append(("requests", "true"))
            #endif

            let result = try await object(at: "/HomeScreen/Sections", query: query, userSession: userSession)
            let items = result["Items"] as? [[String: Any]] ?? []

            if items.isEmpty {
                break
            }

            listed += items

            if items.count < Self.pageSize {
                break
            }
        }

        var seen = Set<String>()
        let sections = listed
            .compactMap(GratisHomeSection.init)
            .filter { seen.insert($0.key).inserted }

        let results = RowResults()

        await withTaskGroup(of: Void.self) { group in
            for section in sections where !section.isNative {
                group.addTask { @MainActor in
                    do {
                        if section.isRequest {
                            results.requests[section.key] = try await self.requests(for: section, userSession: userSession)
                        } else {
                            results.patches[section.key] = try await self.patches(for: section, userSession: userSession)
                        }
                    } catch {
                        // One row failing leaves that row out. The rest are drawn.
                        results.failedKeys.append(section.key)
                    }
                }
            }
        }

        try Task.checkCancellation()

        let rows = sections.compactMap { section -> GratisHomeRow? in
            if let requests = results.requests[section.key] {
                return GratisHomeRow(section: section, patches: [], requests: requests)
            }

            return results.patches[section.key].map { GratisHomeRow(section: section, patches: $0) }
        }

        return .rows(
            GratisHomeSnapshot(
                userID: userSession.user.id,
                serverID: userSession.server.id,
                fetchedAt: .now,
                listed: listed,
                sections: sections,
                rows: rows,
                failedKeys: results.failedKeys.sorted()
            )
        )
    }

    private func patches(for section: GratisHomeSection, userSession: UserSession) async throws -> [ItemPatch] {
        try await userSession.client.send(cards(of: section, userSession: userSession)).patches()
    }

    private func requests(for section: GratisHomeSection, userSession: UserSession) async throws -> [GratisRequestTitle] {
        let titles = try await userSession.client.send(cards(of: section, userSession: userSession)).value.items ?? []
        var seen = Set<GratisRequestTitle.ID>()

        return titles
            .compactMap(GratisRequestTitle.init)
            .filter { seen.insert($0.id).inserted }
    }

    private func cards(of section: GratisHomeSection, userSession: UserSession) -> Request<BaseItemDtoQueryResult> {
        var query: [(String, String?)] = [("userId", userSession.user.id)]

        if let additionalData = section.additionalData {
            query.append(("additionalData", additionalData))
        }

        let name = section.section.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? section.section

        return Request(path: "/HomeScreen/Section/\(name)", method: .get, query: query)
    }

    private func object(
        at path: String,
        query: [(String, String?)]? = nil,
        userSession: UserSession
    ) async throws -> [String: Any] {
        let request = Request<Data>(path: path, method: .get, query: query)
        let response = try await userSession.client.send(request)

        guard let object = try JSONSerialization.jsonObject(with: response.value) as? [String: Any] else {
            throw CocoaError(.coderInvalidValue)
        }

        return object
    }
}

#if DEBUG
/// Debug only launch arguments for the home page. They never change the server.
///
/// - `-GratisDebugHomePluginOff YES` behaves as if the plugin said it is off
/// - `-GratisDebugHomeSlow YES` behaves as if the server never answered
/// - `-GratisDebugHomeLate YES` behaves as if the rows took eight seconds longer to arrive
/// - `-GratisDebugHomeShortHold YES` keeps a fetched set for one minute, not thirty
/// - `-GratisDebugHomeSpotlightOff YES` behaves as if the server had no spotlight list
/// - `-GratisDebugHomeSpotlightSlow YES` behaves as if the spotlight list never arrived
/// - `-GratisDebugHomeSpotlightLate YES` behaves as if the spotlight list arrived eight
///   seconds late, after the rows
/// - `-GratisDebugHomeNoAutoplay YES` behaves as if tvOS had video previews switched off
/// - `-GratisDebugHomeNoTrailers YES` behaves as if no title had a trailer file
/// - `-GratisDebugHomeShortTrailer YES` ends a banner trailer after ten seconds
/// - `-GratisDebugHomeFirstRows 2` draws that many rows with the page on Apple TV, not three
enum GratisHomeDebugSwitches {

    static var pluginOff: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomePluginOff")
    }

    static var slow: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeSlow")
    }

    static var late: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeLate")
    }

    static let lateSeconds: TimeInterval = 8

    static var shortHold: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeShortHold")
    }

    static var spotlightOff: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeSpotlightOff")
    }

    static var spotlightSlow: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeSpotlightSlow")
    }

    static var spotlightLate: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeSpotlightLate")
    }

    static let spotlightLateSeconds: TimeInterval = 8

    static var noAutoplay: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeNoAutoplay")
    }

    static var noTrailers: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeNoTrailers")
    }

    static var shortTrailer: Bool {
        UserDefaults.standard.bool(forKey: "GratisDebugHomeShortTrailer")
    }

    static var firstRows: Int? {
        let count = UserDefaults.standard.integer(forKey: "GratisDebugHomeFirstRows")

        return count > 0 ? count : nil
    }
}
#endif
