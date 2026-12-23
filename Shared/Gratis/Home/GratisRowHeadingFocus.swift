//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Combine
import Defaults
import JellyfinAPI
import SwiftUI

extension EnvironmentValues {

    /// Whether a row's heading can take focus. It is true everywhere except the
    /// Gratis home page on Apple TV, which switches headings off until a card has
    /// focus, so that focus arriving on the page lands on a card.
    @Entry
    var gratisRowHeadingsTakeFocus: Bool = true

    /// The id of the home page row a card is in. Set for every row. On Apple TV the
    /// home page uses it to tell apart two cards of one title in two rows.
    @Entry
    var gratisHomeRowID: String?

    /// Limits how many rows of a page are drawn. `nil` everywhere except the Gratis home
    /// page on Apple TV.
    @Entry
    var gratisRowStaging: GratisRowStaging?
}

/// How many rows of a page are drawn, counted from the top. `nil` is all of them. The
/// Gratis home page on Apple TV sets a limit from when it shows until a card has had
/// focus and the rows below have been added. With no card in focus the rows are added
/// four seconds after they arrive.
///
/// The limit is held in an object so that a change to it redraws only the stack of
/// rows. A plain value in the environment would make every view that reads the whole
/// environment, such as each card's picture, run again on every step.
@Observable
final class GratisRowStaging {

    var limit: Int?

    /// How many rows the page's stack of rows has. The stack of rows writes it. A preference cannot carry it,
    /// because the rows sit in a focus scope of their own and a preference stops there.
    var rows = 0

    /// The rows the page's stack of rows draws, in order, banner included. The Gratis home page on Apple TV
    /// reads it when focus comes back and the card it left is gone. Not observed: nothing redraws when it changes.
    @ObservationIgnored
    private(set) var groups: [any ContentGroup] = []

    init(limit: Int?) {
        self.limit = limit
    }

    /// The stack of rows calls this when its rows change.
    @MainActor
    func didDraw(_ groups: [any ContentGroup]) {
        self.groups = groups
        #if DEBUG
        GratisDebugCardMarks.shared.pick(from: groups)
        #endif

        if rows != groups.count {
            rows = groups.count
        }
    }
}

@MainActor
extension View {

    /// The Gratis hook in `ContentGroupVStack`. Tells the home page on Apple TV that its rows are here, how many
    /// there are, and which. A rebuild can keep every row's id and still bring new rows, so the rows' models are
    /// compared too. Does nothing where there is no `gratisRowStaging`, which is everywhere but that page.
    @ContentBuilder
    func gratisRowsDrawn(_ groups: [any ContentGroup], staging: GratisRowStaging?) -> some View {
        onChange(of: groups.map { ObjectIdentifier($0.viewModel as AnyObject) }, initial: true) {
            staging?.didDraw(groups)
        }
    }
}

/// A row of cards on the home page, as its own model holds it now. The banner is not one.
///
/// Focus return reads the cards' ids from it, and the UIKit home page on Apple TV draws the row from it, so both
/// know each card by the same id.
@MainActor
protocol GratisHomeCardRow {

    var id: String { get }
    var gratisCardCount: Int { get }

    /// The id each card is known by on the home page, in the row's order.
    var gratisCardIDs: [AnyPoster.ID] { get }

    /// The row's heading.
    var gratisRowTitle: String { get }

    /// The heading is a button that opens the row's library.
    var gratisHeadingOpensLibrary: Bool { get }

    var gratisRowDisplayType: PosterDisplayType { get }

    /// Tells just before the row's cards change.
    var gratisRowChanges: AnyPublisher<Void, Never> { get }

    /// The row's cards for a page that draws them itself, with each picture asked for `pixelWidth` pixels wide. In
    /// the row's order, with the ids of `gratisCardIDs`.
    func gratisCards(pixelWidth: Int) -> [GratisHomeRowCard]

    func gratisSelectCard(at index: Int, router: Router.Wrapper, namespace: Namespace.ID)

    func gratisOpenLibrary(router: Router.Wrapper)

    /// The title a card stands for, as it is now, for the card's menu. Nil for a card that is not a Jellyfin title.
    func gratisItem(at index: Int) -> BaseItemDto?

    /// The row's own context, which its cards choose their pictures and marks from.
    var gratisViewContext: ViewContext { get }
}

/// A card of a home row, as a page that draws its own cards needs it.
struct GratisHomeRowCard: Hashable {

    let id: AnyPoster.ID
    let title: String
    let imageURL: URL?
    let look: GratisHomeCardLook

    /// Cards for a row's elements, each picture asked for `pixelWidth` pixels wide.
    ///
    /// - Parameter viewContext: the row's own context. The SwiftUI row adds `isThumb` to it
    ///   (`PosterHStackLibrarySection`) and its cards choose their pictures and marks from both, so these do too.
    /// - Parameter row: the row's id.
    @MainActor
    static func cards(
        _ elements: [some Poster],
        displayType: PosterDisplayType,
        pixelWidth: Int,
        viewContext: ViewContext,
        row: String
    ) -> [GratisHomeRowCard] {
        let configuration = Defaults[.Customization.Poster.configuration]
        var values = EnvironmentValues()
        values.viewContext = viewContext.union(.isThumb)
        values.posterConfiguration = configuration
        let isInResume = values.viewContext.contains(.isInResume)

        return elements.map { element in
            GratisHomeRowCard(
                id: AnyPoster(element).id,
                title: element.displayTitle,
                imageURL: element
                    .imageSources(
                        for: displayType,
                        size: .custom(width: CGFloat(pixelWidth)),
                        environment: element.resolveEnvironment(values)
                    )
                    .compactMap(\.url)
                    .first,
                look: GratisHomeCardLook(element, configuration: configuration, isInResume: isInResume, row: row)
            )
        }
    }
}

extension PosterGroup: GratisHomeCardRow {

    var gratisCardCount: Int {
        viewModel.elements.count
    }

    var gratisCardIDs: [AnyPoster.ID] {
        viewModel.elements.map { AnyPoster($0).id }
    }

    var gratisRowTitle: String {
        displayTitle
    }

    var gratisHeadingOpensLibrary: Bool {
        environment.isHeaderButtonEnabled
    }

    var gratisRowDisplayType: PosterDisplayType {
        posterDisplayType
    }

    var gratisRowChanges: AnyPublisher<Void, Never> {
        viewModel.objectWillChange.map { _ in () }.eraseToAnyPublisher()
    }

    func gratisCards(pixelWidth: Int) -> [GratisHomeRowCard] {
        GratisHomeRowCard.cards(
            viewModel.elements.elements,
            displayType: posterDisplayType,
            pixelWidth: pixelWidth,
            viewContext: environment.viewContext,
            row: id
        )
    }

    func gratisItem(at index: Int) -> BaseItemDto? {
        let elements = viewModel.elements.elements

        guard elements.indices.contains(index) else { return nil }

        return (elements[index] as? ItemEntry)?.snapshot ?? (elements[index] as? BaseItemDto)
    }

    var gratisViewContext: ViewContext {
        environment.viewContext
    }

    func gratisSelectCard(at index: Int, router: Router.Wrapper, namespace: Namespace.ID) {
        let elements = viewModel.elements.elements

        guard elements.indices.contains(index) else { return }

        elements[index].libraryDidSelectElement(router: router, in: namespace)
    }

    func gratisOpenLibrary(router: Router.Wrapper) {
        router.route(to: .library(library: viewModel.library, displayTitle: displayTitle))
    }
}

/// How many rows a page's stack of rows has, drawn or not. Zero while the page has
/// no rows, as when it is loading. The Gratis home page on Apple TV reads it to know
/// when its rows are on the page and how many there are to add.
struct GratisRowCountKey: PreferenceKey {

    static let defaultValue = 0

    static func reduce(value: inout Int, nextValue: () -> Int) {
        value = max(value, nextValue())
    }
}
