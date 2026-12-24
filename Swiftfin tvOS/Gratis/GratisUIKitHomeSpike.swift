//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG

import Combine
import JellyfinAPI
import SwiftUI
import UIKit

/// The home page drawn by one UIKit collection view, debug builds only for now: the UIKit rebuild's first page.
/// Launch with `-GratisDebugHomeUIKit YES`. Without it the home page is the usual one.
///
/// The rows are the same as the SwiftUI page's: the same provider, the same groups in the same order, the same
/// row view models, so the stock rows of a server without the home screen plugin are drawn too. Each row is a
/// horizontal section of a compositional layout. A row of cards is read through `GratisHomeCardRow`, the same
/// protocol focus return reads, so both know a card by one id. A card is a picture, decoded at the card's own
/// size in pixels, that grows a little when it has focus. There is no glass or trailer yet, and no row staging. A
/// row's heading is a supplementary view that opens the row's library, and it follows the heading rule: it takes
/// focus only once a card has had focus. The page's other duties (the ink background, the speed test, focus return's
/// hooks and the heading rule) run through `GratisHomePageDuties`, as on the SwiftUI page.
///
/// Focus moves as on the SwiftUI page: the SwiftUI page's spinner holds it while the rows load and the first card takes it, a row
/// that has had focus takes it back on the card it left (`GratisUIKitHomeFocus`), and Back from a title or the player
/// goes to the card `GratisHomeFocusReturn` asks for.
///
/// The data source is a diffable one keyed by row and card, and a row's change is applied without reloading the
/// cards that stayed, so focus stays on its card when the rows update.
struct GratisUIKitHomeSpikePage: View {

    @Namespace
    private var namespace

    @Router
    private var router

    @StateObject
    private var viewModel: ContentGroupViewModel<GratisHomeContentGroupProvider>

    @StateObject
    private var focusCoordinator = FocusCoordinator(waitingFor: "gratis-uikit-home", focusPlaceholder: true)

    /// Holds the rows for focus return. Every row is drawn at once, so there is no limit.
    @State
    private var staging = GratisRowStaging(limit: nil)

    @State
    private var isFocusOnCard = false

    @State
    private var isFocusOnPage = false

    @State
    private var headingsTakeFocus = false

    init(provider: GratisHomeContentGroupProvider) {
        _viewModel = StateObject(wrappedValue: ContentGroupViewModel(provider: provider))
    }

    /// The rows, or none while they load.
    private var groups: [any ContentGroup] {
        viewModel.state == .content ? viewModel.groups : []
    }

    @ContentBuilder
    var body: some View {
        ZStack {
            switch viewModel.state {
            // The collection view is there while its rows load too, so it can take focus as soon as they are in.
            case .content, .initial, .refreshing:
                GratisUIKitHomeSpikeView(
                    groups: groups,
                    headingsTakeFocus: headingsTakeFocus,
                    select: { source, index in
                        source.select(index, router: router, namespace: namespace)
                    },
                    openLibrary: { source in
                        source.openLibrary(router: router)
                    },
                    menu: { source, index in
                        source.menu(index, router: router)
                    },
                    focus: { onCard, onPage in
                        isFocusOnCard = onCard
                        isFocusOnPage = onPage

                        if onCard {
                            focusCoordinator.resolveInitialFocus()
                        }
                    }
                )
                .ignoresSafeArea()
                .gratisRowsDrawn(groups, staging: staging)

                // The SwiftUI page's own spinner. It asks for focus once, so focus is on the page when the rows arrive
                // and goes to the first card, not to the tabs. A UIKit view cannot do this: while the tabs have focus,
                // tvOS refuses a view controller's request to move it.
                if viewModel.state != .content {
                    ProgressView()
                        .coordinatedFocus(.placeholder)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea(edges: .all)
                }

            case .error:
                viewModel.error.map(ErrorView.init)
            }
        }
        .environmentObject(focusCoordinator)
        .gratisHomePageDuties(
            staging: staging,
            isFocusOnCard: isFocusOnCard,
            isFocusOnPage: isFocusOnPage,
            headingsTakeFocus: $headingsTakeFocus
        )
        .onFirstAppear {
            viewModel.refresh()
        }
        .sinceLastDisappear { interval in
            viewModel.refreshIfNeeded(sinceLastDisappear: interval)
        }
    }
}

// MARK: - Rows

struct GratisSpikeCard: Hashable {

    struct ID: Hashable {

        let row: String
        let item: AnyHashable
    }

    /// What a banner card draws over its picture, as the SwiftUI banner card does.
    struct Banner: Hashable {

        /// The title's logo, asked for as the SwiftUI banner asks for it. Nil for a title without one, which shows
        /// its name.
        let logoURL: URL?
        /// The logo's box in pixels. The logo is decoded to fit in it.
        let logoPixelSize: CGSize
        /// Year, star rating, age rating and two genres, in capitals.
        let facts: String
        /// The synopsis. Nil when the title has none.
        let overview: String?
        /// The backdrop's blur hash, which fills the card while the picture loads. Nil when the server sent none.
        let blurHash: String?
    }

    let id: ID
    /// The card's place in its row's model, for Select. A title that comes twice in a row is drawn once.
    let index: Int
    let title: String
    let imageURL: URL?
    /// The size the picture is decoded at: the card at its focused size, in pixels.
    let pixelSize: CGSize
    /// What the card shows on its picture and under it. None for a banner card.
    let look: GratisHomeCardLook?
    /// What a banner card shows over its picture. None for a card of a row.
    var banner: Banner?
}

struct GratisSpikeRow {

    enum Shape {

        case banner
        case landscape
        case portrait

        /// The SwiftUI page's sizes: the banner card, and five landscape or seven portrait cards across.
        var cardSize: CGSize {
            switch self {
            case .banner:
                GratisBannerLayout.cardSize
            case .landscape:
                CGSize(width: 328, height: 184.5)
            case .portrait:
                CGSize(width: portraitWidth, height: portraitWidth * 1.5)
            }
        }

        /// Seven cards and the six spaces between them fill the page between its margins.
        private var portraitWidth: CGFloat {
            (1920 - 2 * GratisBannerLayout.pageMargin - 6 * 40) / 7
        }

        /// The space above and below a row's cards, as they measure on the SwiftUI page: above the banner, the room
        /// under the tabs; above a row's cards, the space from its heading.
        var topInset: CGFloat {
            switch self {
            case .banner:
                GratisBannerLayout.verticalPadding + 60
            case .landscape:
                21
            case .portrait:
                30
            }
        }

        var bottomInset: CGFloat {
            self == .banner ? 82 : 60
        }

        var focusScale: CGFloat {
            self == .banner ? GratisBannerLayout.focusScale : 1.08
        }

        /// A card at its focused size, in pixels on a screen of `scale`. The banner's picture is decoded at 1600 pixels
        /// across, as the SwiftUI banner asks for it: the server's backdrops hold little more, and at the screen's own
        /// pixels each one was four times the memory.
        func pixelSize(scale: CGFloat) -> CGSize {
            if self == .banner {
                return cardSize
            }

            return CGSize(
                width: (cardSize.width * focusScale * scale).rounded(.up),
                height: (cardSize.height * focusScale * scale).rounded(.up)
            )
        }
    }

    let id: String
    let title: String?
    let opensLibrary: Bool
    let shape: Shape
    let cards: [GratisSpikeCard]
    /// Upstream's cinematic selection. Down from it stops on the next row's heading (`GratisUIKitHomeFocus`).
    var isSelection = false
}

/// A row the UIKit page draws: the banner, or a row of cards read through `GratisHomeCardRow`.
@MainActor
struct GratisUIKitHomeRowSource {

    enum Kind {

        case banner(GratisBannerContentGroup)
        case cards(any GratisHomeCardRow)
        /// Upstream's cinematic selection, the first group of a server without the home screen plugin: the resume
        /// items, or the latest when nothing is resumed. Drawn as a row of landscape cards for now, without its
        /// backdrop and logo. Down from it stops on the next row's heading, as on the SwiftUI page.
        case selection(CinematicSelectionContentGroupViewModel)
    }

    let kind: Kind
    let id: String
    /// The row's model. A rebuild can keep the row's id and bring a new model.
    let model: ObjectIdentifier

    init?(_ group: any ContentGroup) {
        if let banner = group as? GratisBannerContentGroup {
            kind = .banner(banner)
        } else if let row = group as? any GratisHomeCardRow {
            kind = .cards(row)
        } else if let recentlyAdded = group as? CinematicRecentlyAddedContentGroup {
            // Upstream's Recently Added row of a server without the plugin is a poster row inside its own group.
            kind = .cards(recentlyAdded.viewModel.recentlyAddedGroup)
        } else if let selection = group as? CinematicSelectionContentGroup {
            kind = .selection(selection.viewModel)
        } else {
            return nil
        }

        id = group.id
        model = ObjectIdentifier(group.viewModel as AnyObject)
    }

    var changes: AnyPublisher<Void, Never> {
        switch kind {
        case let .banner(banner):
            banner.viewModel.objectWillChange.map { _ in () }.eraseToAnyPublisher()
        case let .cards(row):
            row.gratisRowChanges
        case let .selection(selection):
            selection.resumeViewModel
                .objectWillChange
                .map { _ in () }
                .merge(with: selection.recentlyAddedViewModel.objectWillChange.map { _ in () })
                .eraseToAnyPublisher()
        }
    }

    func row(scale: CGFloat) -> GratisSpikeRow {
        switch kind {
        case let .banner(banner):
            let size = GratisSpikeRow.Shape.banner.pixelSize(scale: scale)
            // The logo is asked for at the SwiftUI banner's height and decoded to fit its box on this screen.
            let logoBox = GratisBannerLayout.logoSize
            let logoPixelSize = CGSize(width: logoBox.width * scale, height: logoBox.height * scale)
            var seen = Set<String>()
            let cards = banner.viewModel.items.enumerated().compactMap { index, item -> GratisSpikeCard? in
                guard let itemID = item.id, seen.insert(itemID).inserted else { return nil }

                // The picture is the backdrop and nothing else, asked for as the SwiftUI banner asks for it. A title
                // without a backdrop shows ink, not its poster made large.
                let backdrop = item.imageSource(
                    .backdrop,
                    itemID: item.id,
                    environment: ImageSourceOptions(maxWidth: size.width)
                )

                return GratisSpikeCard(
                    id: .init(row: id, item: AnyHashable(itemID)),
                    index: index,
                    title: item.displayTitle,
                    imageURL: backdrop?.url,
                    pixelSize: size,
                    look: nil,
                    banner: GratisSpikeCard.Banner(
                        logoURL: item.imageSource(
                            .logo,
                            itemID: item.id,
                            environment: ImageSourceOptions(maxHeight: logoBox.height)
                        )?.url,
                        logoPixelSize: logoPixelSize,
                        facts: GratisBannerCard.factsLine(for: item),
                        overview: item.overview.flatMap { $0.isEmpty ? nil : $0 },
                        blurHash: backdrop?.blurHash
                    )
                )
            }

            return GratisSpikeRow(id: id, title: nil, opensLibrary: false, shape: .banner, cards: cards)

        case let .cards(row):
            let shape: GratisSpikeRow.Shape = row.gratisRowDisplayType == .landscape ? .landscape : .portrait
            let size = shape.pixelSize(scale: scale)
            var seen = Set<AnyPoster.ID>()
            let cards = row.gratisCards(pixelWidth: Int(size.width)).enumerated().compactMap { index, card -> GratisSpikeCard? in
                guard seen.insert(card.id).inserted else { return nil }

                return GratisSpikeCard(
                    id: .init(row: id, item: AnyHashable(card.id)),
                    index: index,
                    title: card.title,
                    imageURL: card.imageURL,
                    pixelSize: size,
                    look: card.look
                )
            }

            return GratisSpikeRow(
                id: id,
                title: row.gratisRowTitle,
                opensLibrary: row.gratisHeadingOpensLibrary,
                shape: shape,
                cards: cards
            )

        case let .selection(selection):
            let size = GratisSpikeRow.Shape.landscape.pixelSize(scale: scale)
            let isResume = selection.hasResumeItems
            let elements = isResume ? selection.resumeViewModel.elements.elements : selection.recentlyAddedViewModel.elements.elements
            var seen = Set<AnyPoster.ID>()
            let cards = GratisHomeRowCard.cards(
                elements,
                displayType: .landscape,
                pixelWidth: Int(size.width),
                viewContext: isResume ? .isInResume : .init(),
                row: id
            )
            .enumerated()
            .compactMap { index, card -> GratisSpikeCard? in
                guard seen.insert(card.id).inserted else { return nil }

                return GratisSpikeCard(
                    id: .init(row: id, item: AnyHashable(card.id)),
                    index: index,
                    title: card.title,
                    imageURL: card.imageURL,
                    pixelSize: size,
                    look: card.look
                )
            }

            return GratisSpikeRow(id: id, title: nil, opensLibrary: false, shape: .landscape, cards: cards, isSelection: true)
        }
    }

    func select(_ index: Int, router: Router.Wrapper, namespace: Namespace.ID) {
        switch kind {
        case let .banner(banner):
            guard banner.viewModel.items.indices.contains(index) else { return }

            banner.viewModel.items[index].libraryDidSelectElement(router: router, in: namespace)

        case let .cards(row):
            row.gratisSelectCard(at: index, router: router, namespace: namespace)

        case let .selection(selection):
            // As the cinematic selection does: the title page.
            let elements = selection.hasResumeItems
                ? selection.resumeViewModel.elements.elements
                : selection.recentlyAddedViewModel.elements.elements

            guard elements.indices.contains(index) else { return }

            router.route(to: .item(item: elements[index].snapshot))
        }
    }

    /// A card's long press menu. The banner has none, as on the SwiftUI page.
    func menu(_ index: Int, router: Router.Wrapper) -> UIContextMenuConfiguration? {
        let item: BaseItemDto?

        switch kind {
        case .banner:
            item = nil

        case let .cards(row):
            item = row.gratisItem(at: index)

        case let .selection(selection):
            let elements = selection.hasResumeItems
                ? selection.resumeViewModel.elements.elements
                : selection.recentlyAddedViewModel.elements.elements
            item = elements.indices.contains(index) ? elements[index].snapshot : nil
        }

        return item.map { GratisUIKitHomeMenu.configuration(for: $0, router: router) }
    }

    func openLibrary(router: Router.Wrapper) {
        guard case let .cards(row) = kind, row.gratisHeadingOpensLibrary else { return }

        row.gratisOpenLibrary(router: router)
    }
}

// MARK: - View

private struct GratisUIKitHomeSpikeView: UIViewControllerRepresentable {

    let groups: [any ContentGroup]
    let headingsTakeFocus: Bool
    let select: (GratisUIKitHomeRowSource, Int) -> Void
    let openLibrary: (GratisUIKitHomeRowSource) -> Void
    let menu: (GratisUIKitHomeRowSource, Int) -> UIContextMenuConfiguration?
    let focus: (_ onCard: Bool, _ onPage: Bool) -> Void

    func makeUIViewController(context: Context) -> GratisUIKitHomeSpikeController {
        GratisUIKitHomeSpikeController()
    }

    func updateUIViewController(_ controller: GratisUIKitHomeSpikeController, context: Context) {
        controller.select = select
        controller.openLibrary = openLibrary
        controller.menu = menu
        controller.focus = focus
        controller.setHeadingsTakeFocus(headingsTakeFocus)
        controller.show(groups)
    }
}

final class GratisUIKitHomeSpikeController: UIViewController, UICollectionViewDelegate {

    var select: ((GratisUIKitHomeRowSource, Int) -> Void)?
    var openLibrary: ((GratisUIKitHomeRowSource) -> Void)?
    var menu: ((GratisUIKitHomeRowSource, Int) -> UIContextMenuConfiguration?)?

    /// Told when focus moves onto or off the cards, and onto or off the page (a card or a heading).
    var focus: ((_ onCard: Bool, _ onPage: Bool) -> Void)?

    private var isFocusOnCard = false
    private var isFocusOnPage = false
    private var headingsTakeFocus = false

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<String, GratisSpikeCard.ID>!

    private var sources: [GratisUIKitHomeRowSource] = []
    private var rows: [String: GratisSpikeRow] = [:]
    private var cards: [GratisSpikeCard.ID: GratisSpikeCard] = [:]
    private var changes = Set<AnyCancellable>()
    private var isReloadQueued = false

    private let focusRules = GratisUIKitHomeFocus()
    /// The card a focus update made by this page goes to.
    private var wanted: GratisSpikeCard.ID?
    /// Counts focus updates, so a card asked for on the next turn is dropped when focus has moved since.
    private var focusUpdates = 0
    private var focusRequests: AnyCancellable?
    private var focusedCard: GratisSpikeCard.ID?

    /// Trials, each on its own, for measuring: `-GratisDebugHomeFix` with a comma list. `floor` is a focus guide under
    /// the last row that points at the card in focus, so a Down with nowhere to go finds it at once. `bannerBoundary`
    /// brings the banner's row to rest the other way UIKit offers (see `bannerScrolling`).
    private static let fixes = Set(
        (UserDefaults.standard.string(forKey: "GratisDebugHomeFix") ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    )

    /// How the banner's row comes to rest. Each card is a group of its own and the row moves a group at a time, which
    /// is meant to rest the card with focus with its left edge on the page margin, as the SwiftUI banner's does
    /// (`scrollTargetBehavior(.viewAligned)`). With plain continuous scrolling the card stopped 192 points from the
    /// left edge after a press right. The trial `bannerBoundary` scrolls continuously and stops on a group's leading
    /// edge.
    private static let bannerScrolling: UICollectionLayoutSectionOrthogonalScrollingBehavior =
        fixes.contains("bannerBoundary") ? .continuousGroupLeadingBoundary : .groupPaging

    private let floorGuide = UIFocusGuide()

    /// Room under the last row for the trial guide. A guide that touches the card in focus is switched off by UIKit, so
    /// it sits under the cards, and the content inset takes the room back so the page rests where it did.
    private static let floorRoom: CGFloat = fixes.contains("floor") ? 4 : 0

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = UIColor(Color.gratisInk)

        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: makeLayout())
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = .clear
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.delegate = self
        collectionView.accessibilityIdentifier = "gratis-uikit-home"
        view.addSubview(collectionView)

        if Self.fixes.contains("floor") {
            collectionView.addLayoutGuide(floorGuide)
            NSLayoutConstraint.activate([
                floorGuide.leadingAnchor.constraint(equalTo: collectionView.frameLayoutGuide.leadingAnchor),
                floorGuide.trailingAnchor.constraint(equalTo: collectionView.frameLayoutGuide.trailingAnchor),
                floorGuide.bottomAnchor.constraint(equalTo: collectionView.contentLayoutGuide.bottomAnchor),
                floorGuide.heightAnchor.constraint(equalToConstant: 2),
            ])
            floorGuide.isEnabled = false
            collectionView.contentInset.bottom = -Self.floorRoom
        }

        // Back from a title or the player, focus goes to the card it left from.
        focusRequests = GratisHomeFocusReturn.shared.$request.sink { [weak self] request in
            guard let request else { return }

            self?.answer(request.card)
        }

        let cardCell = UICollectionView.CellRegistration<GratisUIKitHomeCardCell, GratisSpikeCard.ID> { [weak self] cell, indexPath, id in
            guard let card = self?.cards[id] else { return }

            cell.show(card, landscape: self?.rows[id.row]?.shape == .landscape, row: indexPath.section)
        }

        let bannerCell = UICollectionView.CellRegistration<GratisUIKitBannerCell, GratisSpikeCard.ID> { [weak self] cell, indexPath, id in
            guard let card = self?.cards[id] else { return }

            cell.show(card, row: indexPath.section)
        }

        let header = UICollectionView.SupplementaryRegistration<GratisSpikeHeader>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            guard let self, let rowID = self.dataSource.sectionIdentifier(for: indexPath.section) else { return }

            let row = self.rows[rowID]
            header.show(
                title: row?.title ?? "",
                opensLibrary: row?.opensLibrary ?? false,
                takesFocus: self.headingsTakeFocus,
                rowID: rowID,
                row: indexPath.section
            ) { [weak self] in
                guard let source = self?.sources.first(where: { $0.id == rowID }) else { return }

                self?.openLibrary?(source)
            }
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { [weak self] collectionView, indexPath, id in
            if self?.rows[id.row]?.shape == .banner {
                collectionView.dequeueConfiguredReusableCell(using: bannerCell, for: indexPath, item: id)
            } else {
                collectionView.dequeueConfiguredReusableCell(using: cardCell, for: indexPath, item: id)
            }
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
        }

        // Rows handed over before the view was there.
        if !sources.isEmpty {
            reload()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // The SwiftUI page hides the tab bar as it scrolls down. tvOS asks the tab's view controller which scroll
        // view to watch for that, and this controller sits inside SwiftUI's, so each parent up to the tab bar
        // controller is told.
        var controller: UIViewController? = self

        while let current = controller, !(current is UITabBarController) {
            current.tabBarObservedScrollView = collectionView
            current.setContentScrollView(collectionView)
            controller = current.parent
        }
    }

    /// The heading rule, from `GratisHomePageDuties`: headings take focus only once a card has had focus.
    func setHeadingsTakeFocus(_ takesFocus: Bool) {
        guard takesFocus != headingsTakeFocus else { return }

        headingsTakeFocus = takesFocus

        guard isViewLoaded else { return }

        for case let header as GratisSpikeHeader in collectionView.visibleSupplementaryViews(
            ofKind: UICollectionView.elementKindSectionHeader
        ) {
            header.takesFocus = takesFocus
        }

        if !takesFocus {
            setNeedsFocusUpdate()
        }
    }

    /// Takes the page's rows. Each row's own changes are watched, as each SwiftUI row watches its view model.
    func show(_ groups: [any ContentGroup]) {
        #if DEBUG
        GratisDebugCardMarks.shared.pick(from: groups)
        #endif

        let sources = groups.compactMap(GratisUIKitHomeRowSource.init)
        let identity = sources.map { "\($0.id) \($0.model)" }

        guard identity != self.sources.map({ "\($0.id) \($0.model)" }) else { return }

        self.sources = sources
        changes.removeAll()

        for source in sources {
            source.changes
                .sink { [weak self] in self?.queueReload() }
                .store(in: &changes)
        }

        reload()
        // The spinner goes in this same update, so the first cards have to be there to take its focus.
        viewIfLoaded?.layoutIfNeeded()
    }

    /// `objectWillChange` comes before the change, so the rows are read on the next turn of the main loop.
    private func queueReload() {
        guard !isReloadQueued else { return }

        isReloadQueued = true

        DispatchQueue.main.async { [weak self] in
            self?.isReloadQueued = false
            self?.reload()
        }
    }

    private func reload() {
        guard isViewLoaded else { return }

        let scale = max(traitCollection.displayScale, 1)
        let newRows = sources.map { $0.row(scale: scale) }.filter(\.cards.isNotEmpty)
        let newCards = Dictionary(newRows.flatMap(\.cards).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var snapshot = NSDiffableDataSourceSnapshot<String, GratisSpikeCard.ID>()

        for row in newRows {
            snapshot.appendSections([row.id])
            snapshot.appendItems(row.cards.map(\.id), toSection: row.id)
        }

        // A card that stayed but whose picture or title changed is configured again in place, not reloaded, so a
        // card with focus keeps it.
        let changed = newCards.filter { id, card in cards[id].map { $0 != card } ?? false }.map(\.key)
        snapshot.reconfigureItems(changed)

        rows = Dictionary(newRows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        cards = newCards

        dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, _ in
            let rowID = self?.dataSource?.sectionIdentifier(for: sectionIndex)
            let row = rowID.flatMap { self?.rows[$0] }
            let shape = row?.shape ?? .portrait
            // Nothing follows the last row, so it has no space under it but the screen's own margin, as on the SwiftUI page.
            let isLast = sectionIndex + 1 == self?.dataSource?.snapshot().numberOfSections
            // A card row's cards keep room under the picture for the title and the line under it.
            let size = shape == .banner ? shape.cardSize : CGSize(
                width: shape.cardSize.width,
                height: shape.cardSize.height + GratisUIKitHomeCardCell.labelGap + GratisUIKitHomeCardCell.labelHeight
            )

            let item = NSCollectionLayoutItem(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1))
            )
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .absolute(size.width), heightDimension: .absolute(size.height)),
                subitems: [item]
            )

            let section = NSCollectionLayoutSection(group: group)
            // The margins are from the screen's edge, as on the SwiftUI page, not from the safe area.
            section.contentInsetsReference = .none
            section.orthogonalScrollingBehavior = shape == .banner ? Self.bannerScrolling : .continuous
            section.interGroupSpacing = shape == .banner ? GratisBannerLayout.spacing : 40
            section.contentInsets = .init(
                top: shape.topInset,
                leading: GratisBannerLayout.pageMargin,
                bottom: isLast ? Self.floorRoom : shape.bottomInset,
                // The banner keeps room after its last card, so that card can rest on the page margin like every other.
                trailing: shape == .banner ? GratisBannerLayout.roomAfterLastCard : GratisBannerLayout.pageMargin
            )

            // A row with a title has its heading. The banner and upstream's cinematic selection have none.
            if row?.title != nil {
                section.boundarySupplementaryItems = [
                    NSCollectionLayoutBoundarySupplementaryItem(
                        layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(GratisSpikeHeader.height)),
                        elementKind: UICollectionView.elementKindSectionHeader,
                        alignment: .top
                    ),
                ]
            }

            return section
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let rowID = dataSource.sectionIdentifier(for: indexPath.section),
              let id = dataSource.itemIdentifier(for: indexPath),
              let card = cards[id],
              let source = sources.first(where: { $0.id == rowID })
        else { return }

        select?(source, card.index)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first,
              let id = dataSource.itemIdentifier(for: indexPath),
              let card = cards[id],
              let source = sources.first(where: { $0.id == id.row })
        else { return nil }

        return menu?(source, card.index)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfiguration _: UIContextMenuConfiguration,
        highlightPreviewForItemAt indexPath: IndexPath
    ) -> UITargetedPreview? {
        (collectionView.cellForItem(at: indexPath) as? GratisUIKitHomeCardCell)?.menuPreview
    }

    // MARK: Focus

    override var preferredFocusEnvironments: [any UIFocusEnvironment] {
        if let wanted, let path = dataSource.indexPath(for: wanted), let cell = collectionView.cellForItem(at: path) {
            return [cell]
        }

        return [collectionView]
    }

    /// Where a view of the page sits: a card, or a row's heading.
    private func place(of view: UIView?) -> GratisUIKitHomeFocus.Place? {
        if let cell = view as? UICollectionViewCell {
            return collectionView.indexPath(for: cell).flatMap(dataSource.itemIdentifier).map { .card($0) }
        }

        return (view as? GratisSpikeHeader)?.rowID.map { .heading(row: $0) }
    }

    override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool {
        guard super.shouldUpdateFocus(in: context) else { return false }
        guard !context.focusHeading.isEmpty,
              let previous = place(of: context.previouslyFocusedView),
              let next = place(of: context.nextFocusedView),
              let card = focusRules.card(
                  for: context.focusHeading,
                  from: previous,
                  to: next,
                  cards: rows[next.row]?.cards.map(\.id) ?? [],
                  fromSelection: rows[previous.row]?.isSelection ?? false
              )
        else { return true }

        // tvOS's pick is refused before it shows, and the page gives focus to the row's own card on the next turn.
        let before = focusUpdates

        DispatchQueue.main.async { [weak self] in
            guard let self, self.focusUpdates == before else { return }

            self.moveFocus(to: card)
        }

        return false
    }

    /// Gives focus to a card, scrolled to first when it is not on the screen.
    private func moveFocus(to id: GratisSpikeCard.ID) {
        guard let path = dataSource.indexPath(for: id) else { return }

        collectionView.layoutIfNeeded()

        if collectionView.cellForItem(at: path) == nil {
            // A banner card rests at the leading side of its row, not in the middle of the screen: the left, or the
            // right in a right to left language.
            let leading: UICollectionView.ScrollPosition =
                collectionView.effectiveUserInterfaceLayoutDirection == .rightToLeft ? .right : .left
            let across: UICollectionView.ScrollPosition = rows[id.row]?.shape == .banner ? leading : .centeredHorizontally

            collectionView.scrollToItem(at: path, at: [.centeredVertically, across], animated: false)
            collectionView.layoutIfNeeded()
        }

        guard let cell = collectionView.cellForItem(at: path), !cell.isFocused else { return }

        wanted = id
        defer { wanted = nil }
        setNeedsFocusUpdate()
        updateFocusIfNeeded()

        // The page can move focus itself only while focus is on it.
        if !cell.isFocused {
            UIFocusSystem.focusSystem(for: self)?.requestFocusUpdate(to: cell)
        }
    }

    private func answer(_ card: GratisHomeFocusReturn.Card) {
        let id: GratisSpikeCard.ID? = switch card {
        case let .banner(item):
            cards.keys.first { rows[$0.row]?.shape == .banner && $0.item == AnyHashable(item) }
        case let .poster(item, row):
            cards.keys.first { rows[$0.row]?.shape != .banner && $0.item == AnyHashable(item) && (row == nil || $0.row == row) }
        }

        guard let id else { return }

        moveFocus(to: id)
    }

    /// The card as focus return knows it.
    private func returnCard(for id: GratisSpikeCard.ID) -> GratisHomeFocusReturn.Card? {
        if let item = id.item.base as? AnyPoster.ID {
            .poster(item, row: id.row)
        } else if let item = id.item.base as? String {
            .banner(item)
        } else {
            nil
        }
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)

        focusUpdates += 1

        // The card left can be gone from the page by now, so it is remembered, not looked up.
        if let card = focusedCard.flatMap(returnCard) {
            GratisHomeFocusReturn.shared.lost(card)
        }

        focusedCard = nil

        // The trial guide is live only while a card of the last row has focus, and points at that card.
        if Self.fixes.contains("floor") {
            var floorCell: UICollectionViewCell?

            if let cell = context.nextFocusedView as? UICollectionViewCell,
               let path = collectionView.indexPath(for: cell),
               path.section + 1 == collectionView.numberOfSections {
                floorCell = cell
            }

            if floorCell != nil, !floorGuide.isEnabled {
                GratisDebugFocusLog.note(
                    "floor guide \(floorGuide.layoutFrame), content height \(collectionView.contentSize.height)"
                )
            }

            floorGuide.isEnabled = floorCell != nil

            if let floorCell {
                floorGuide.preferredFocusEnvironments = [floorCell]
            } else {
                floorGuide.preferredFocusEnvironments = []
            }
        }

        if case let .card(id) = place(of: context.nextFocusedView) {
            focusedCard = id
            focusRules.took(id)

            if let card = returnCard(for: id) {
                GratisHomeFocusReturn.shared.took(card, title: cards[id]?.title ?? "")
            }
        }

        let next = context.nextFocusedView
        let onCard = next is UICollectionViewCell && next?.isDescendant(of: collectionView) == true
        let onPage = next?.isDescendant(of: view) ?? false

        guard onCard != isFocusOnCard || onPage != isFocusOnPage else { return }

        isFocusOnCard = onCard
        isFocusOnPage = onPage
        focus?(onCard, onPage)
    }
}

// MARK: - Headings

/// A row's heading. One that opens the row's library is a button the remote reaches by going up from the row,
/// as on the SwiftUI page, and only while headings take focus. With focus it shows a chevron on a capsule.
private final class GratisSpikeHeader: UICollectionReusableView {

    /// The SwiftUI row's heading: title 3, semibold.
    static let font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .title3).pointSize, weight: .semibold)
    /// The heading's height: its line and the capsule's padding above and below.
    static let height = (font.lineHeight + 16).rounded(.up)

    private let label = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.forward"))
    private let capsule = UIView()
    private var opensLibrary = false
    private var open: (() -> Void)?
    private(set) var rowID: String?

    /// Whether the heading can take focus now: the heading rule.
    var takesFocus = false {
        didSet {
            guard takesFocus != oldValue else { return }

            setNeedsFocusUpdate()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        capsule.backgroundColor = UIColor(white: 1, alpha: 0.16)
        capsule.alpha = 0
        addSubview(capsule)

        label.font = Self.font
        label.textColor = .white
        addSubview(label)

        chevron.tintColor = UIColor(white: 1, alpha: 0.6)
        chevron.preferredSymbolConfiguration = .init(font: .preferredFont(forTextStyle: .title3))
        chevron.alpha = 0
        addSubview(chevron)

        isAccessibilityElement = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(title: String, opensLibrary: Bool, takesFocus: Bool, rowID: String, row: Int, open: @escaping () -> Void) {
        label.text = title
        self.rowID = rowID
        self.opensLibrary = opensLibrary
        self.takesFocus = takesFocus
        self.open = open

        accessibilityLabel = title
        accessibilityIdentifier = "gratis-uikit-heading-\(row)"
        accessibilityTraits = opensLibrary ? .button : .staticText
        accessibilityCustomActions = opensLibrary
            ? [UIAccessibilityCustomAction(name: L10n.openLibrary) { [weak self] _ in
                self?.open?()
                return true
            }]
            : nil

        setNeedsLayout()
    }

    override var canBecomeFocused: Bool {
        opensLibrary && takesFocus
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let text = label.sizeThatFits(bounds.size)
        label.frame = CGRect(x: 0, y: ((bounds.height - text.height) / 2).rounded(), width: text.width, height: text.height)

        let mark = chevron.sizeThatFits(bounds.size)
        chevron.frame = CGRect(x: label.frame.maxX + 3, y: label.frame.midY - mark.height / 2, width: mark.width, height: mark.height)

        let around = label.frame.union(chevron.frame).insetBy(dx: -16, dy: -8)
        capsule.frame = around
        capsule.layer.cornerRadius = around.height / 2
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard isFocused, presses.contains(where: { $0.type == .select }) else {
            super.pressesEnded(presses, with: event)
            return
        }

        open?()
    }

    override func accessibilityActivate() -> Bool {
        guard opensLibrary else { return false }

        open?()
        return true
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)

        coordinator.addCoordinatedAnimations { [self] in
            capsule.alpha = isFocused ? 1 : 0
            chevron.alpha = isFocused ? 1 : 0
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        open = nil
        opensLibrary = false
        takesFocus = false
    }
}

#endif
