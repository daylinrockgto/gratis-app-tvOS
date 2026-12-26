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
import SwiftUI

/// Titles for a search that the library does not have, so they can be asked for right there, as in the
/// Gratis Android TV app and on the website.
///
/// The library's own results never wait for these. Reading them starts beside the search and the rows join
/// when the answer is here. No answer, a slow one or a server without this part leaves the search page as it
/// always was.
@MainActor
enum GratisSearchTitles {

    /// The rows for a search. `library` is what the search itself shows, so nothing is shown twice.
    static func groups(query: String?, library: [any ContentGroup]) -> [any ContentGroup] {
        guard let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), query.count > 1 else { return [] }

        let viewModel = GratisSearchTitlesViewModel(query: query, library: library)

        return [
            GratisSearchOwnCopiesGroup(viewModel: viewModel),
            GratisSearchRequestGroup(viewModel: viewModel),
        ]
    }
}

@MainActor
final class GratisSearchTitlesViewModel: ViewModel, WithRefresh {

    /// Not on Gratis yet, or asked for already.
    @Published
    private(set) var titles: [GratisRequestTitle] = []

    /// On Gratis, some of them under another name than the one that was searched for.
    @Published
    private var found: [ItemEntry] = []

    private static let budget: TimeInterval = 8
    private static let limit = 20

    private let library: [any ContentGroup]
    private let query: String
    private var reading: Task<Void, Never>?

    /// Your own copies that the search itself did not find.
    var ownCopies: [ItemEntry] {
        let shown = Set(
            library
                .compactMap { ($0 as? PosterGroup<ItemLibrary>)?.viewModel.elements.map(\.itemID) }
                .flatMap(\.self)
        )

        return found.filter { !shown.contains($0.itemID) }
    }

    init(query: String, library: [any ContentGroup]) {
        self.library = library
        self.query = query

        super.init()
    }

    func refresh() {
        start()
    }

    /// Returns at once. The page waits for every row before it draws the first one.
    func refresh() async {
        start()
    }

    private func start() {
        reading?.cancel()
        reading = Task { [weak self] in
            await self?.read()
        }
    }

    private func read() async {
        guard let userSession else { return }

        do {
            let items = try await search(userSession: userSession)
            try Task.checkCancellation()

            var seen = Set<GratisRequestTitle.ID>()
            titles = items
                .compactMap { GratisRequestTitle(item: $0) }
                .filter { seen.insert($0.id).inserted }

            let ownIDs = items
                .filter { $0.providerIDs?["GratisState"] == "available" }
                .compactMap(\.id)

            guard ownIDs.isNotEmpty else { return }

            var parameters = Paths.GetItemsParameters()
            parameters.enableUserData = true
            parameters.fields = PosterSubtitleField.itemFields
            parameters.ids = ownIDs
            parameters.userID = userSession.user.id

            let own = try await send(Paths.getItems(parameters: parameters)).items
            try Task.checkCancellation()

            found = ownIDs
                .compactMap { id in own.first { $0.id == id } }
                .map { ItemEntry(item: $0) }
        } catch {
            if !Task.isCancelled {
                logger.warning("Gratis search: no titles to request. \(type(of: error))")
            }
        }
    }

    private func search(userSession: UserSession) async throws -> [BaseItemDto] {
        let request = Request<BaseItemDtoQueryResult>(
            path: "/HomeScreen/DiscoverSearch",
            method: .get,
            query: [("query", query), ("limit", "\(Self.limit)")]
        )
        let client = userSession.client

        return try await withThrowingTaskGroup(of: [BaseItemDto].self) { group in
            group.addTask {
                try await client.send(request).value.items ?? []
            }
            group.addTask {
                try await Task.sleep(for: .seconds(Self.budget))
                throw URLError(.timedOut)
            }

            defer { group.cancelAll() }

            return try await group.next() ?? []
        }
    }
}

// MARK: - Not on Gratis yet

private struct GratisSearchRequestGroup: ContentGroup {

    let viewModel: GratisSearchTitlesViewModel

    var id: String {
        "gratis-search-requests"
    }

    var _shouldBeResolved: Bool {
        viewModel.titles.isNotEmpty
    }

    @ContentBuilder
    func body(with viewModel: GratisSearchTitlesViewModel) -> some View {
        GratisSearchRequestRow(viewModel: viewModel)
    }
}

private struct GratisSearchRequestRow: View {

    @ObservedObject
    var viewModel: GratisSearchTitlesViewModel

    @ContentBuilder
    var body: some View {
        #if os(tvOS)
        GratisTVRequestRow(titles: viewModel.titles, title: L10n.gratisNotOnGratisYet)
        #else
        GratisPhoneRequestRow(titles: viewModel.titles, title: L10n.gratisNotOnGratisYet, isSearch: true) { _ in }
        #endif
    }
}

// MARK: - Also on Gratis

private struct GratisSearchOwnCopiesGroup: ContentGroup {

    let viewModel: GratisSearchTitlesViewModel

    var id: String {
        "gratis-search-own-copies"
    }

    var _shouldBeResolved: Bool {
        viewModel.ownCopies.isNotEmpty
    }

    @ContentBuilder
    func body(with viewModel: GratisSearchTitlesViewModel) -> some View {
        GratisSearchOwnCopiesRow(viewModel: viewModel)
    }
}

private struct GratisSearchOwnCopiesRow: View {

    @ObservedObject
    var viewModel: GratisSearchTitlesViewModel

    @Router
    private var router

    @ContentBuilder
    var body: some View {
        ContentGroupSection {
            PosterHStack(
                elements: viewModel.ownCopies,
                displayType: .portrait,
                size: .small
            ) { item, namespace in
                item.libraryDidSelectElement(router: router, in: namespace)
            }
            .focusSection()
        } header: {
            GratisSearchRowHeading(title: L10n.gratisAlsoOnGratis)
        }
        .focusSection()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.gratisAlsoOnGratis)
    }
}

struct GratisSearchRowHeading: View {

    let title: String

    @ContentBuilder
    var body: some View {
        Text(title)
            .font(.title3)
            .fontWeight(.semibold)
            .lineLimit(1)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .edgePadding(.horizontal)
            .accessibilityAddTraits(.isHeader)
    }
}
