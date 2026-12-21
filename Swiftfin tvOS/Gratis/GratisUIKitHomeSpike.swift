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
import Nuke
import SwiftUI
import UIKit

/// A spike, debug builds only: the home page drawn by one UIKit collection view, to measure how much of a held
/// Down's hitch time the SwiftUI rows cost. Launch with `-GratisDebugHomeUIKit YES`. Without it the home page is
/// the usual one.
///
/// The rows are the same as the SwiftUI page's: the same provider, the same groups in the same order, the same
/// row view models. Each row is a horizontal section of a compositional layout. A card is a plain picture that
/// grows a little when it has focus. There is no glass, badge, progress bar, title, trailer or shadow, and no row
/// staging. The page's other duties (the ink background, the speed test, focus return's hooks and the heading
/// rule) run through `GratisHomePageDuties`, as on the SwiftUI page.
///
/// The data source is a diffable one keyed by row and title, and a row's change is applied without reloading the
/// cards that stayed, so focus stays on its card when the rows update.
struct GratisUIKitHomeSpikePage: View {

    @Namespace
    private var namespace

    @Router
    private var router

    @StateObject
    private var viewModel: ContentGroupViewModel<GratisHomeContentGroupProvider>

    /// Holds the rows for focus return. Every row is drawn at once, so there is no limit.
    @State
    private var staging = GratisRowStaging(limit: nil)

    @State
    private var isFocusOnCard = false

    @State
    private var headingsTakeFocus = false

    init(provider: GratisHomeContentGroupProvider) {
        _viewModel = StateObject(wrappedValue: ContentGroupViewModel(provider: provider))
    }

    @ContentBuilder
    var body: some View {
        ZStack {
            switch viewModel.state {
            case .content:
                GratisUIKitHomeSpikeView(
                    groups: viewModel.groups,
                    select: { source, index in
                        source.spikeSelect(index, router: router, namespace: namespace)
                    },
                    focusOnCard: { onCard in
                        isFocusOnCard = onCard
                    }
                )
                .ignoresSafeArea()
                .gratisRowsDrawn(viewModel.groups, staging: staging)

            case .error:
                viewModel.error.map(ErrorView.init)

            case .initial, .refreshing:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // The headings here cannot take focus yet, so a card is the only place focus can be on the page.
        .gratisHomePageDuties(
            staging: staging,
            isFocusOnCard: isFocusOnCard,
            isFocusOnPage: isFocusOnCard,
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

    let id: ID
    let title: String
    let imageURL: URL?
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
                CGSize(width: 223, height: 334.5)
            }
        }
    }

    let id: String
    let title: String?
    let shape: Shape
    let cards: [GratisSpikeCard]
}

/// A home row the spike can draw.
@MainActor
protocol GratisSpikeRowSource {

    var id: String { get }
    var spikeModel: AnyObject { get }
    var spikeChanges: AnyPublisher<Void, Never> { get }

    func spikeRow() -> GratisSpikeRow
    func spikeSelect(_ index: Int, router: Router.Wrapper, namespace: Namespace.ID)
}

extension PosterGroup: GratisSpikeRowSource {

    var spikeModel: AnyObject {
        viewModel
    }

    var spikeChanges: AnyPublisher<Void, Never> {
        viewModel.objectWillChange.map { _ in () }.eraseToAnyPublisher()
    }

    func spikeRow() -> GratisSpikeRow {
        var seen = Set<AnyHashable>()
        let cards = viewModel.elements.elements.compactMap { element -> GratisSpikeCard? in
            guard seen.insert(AnyHashable(element.id)).inserted else { return nil }

            return GratisSpikeCard(
                id: .init(row: id, item: AnyHashable(element.id)),
                title: element.displayTitle,
                imageURL: element.imageSources(for: posterDisplayType, size: posterSize).compactMap(\.url).first
            )
        }

        return GratisSpikeRow(
            id: id,
            title: displayTitle,
            shape: posterDisplayType == .landscape ? .landscape : .portrait,
            cards: cards
        )
    }

    func spikeSelect(_ index: Int, router: Router.Wrapper, namespace: Namespace.ID) {
        let elements = viewModel.elements.elements

        guard elements.indices.contains(index) else { return }

        elements[index].libraryDidSelectElement(router: router, in: namespace)
    }
}

extension GratisBannerContentGroup: GratisSpikeRowSource {

    var spikeModel: AnyObject {
        viewModel
    }

    var spikeChanges: AnyPublisher<Void, Never> {
        viewModel.objectWillChange.map { _ in () }.eraseToAnyPublisher()
    }

    func spikeRow() -> GratisSpikeRow {
        var seen = Set<String>()
        let cards = viewModel.items.compactMap { item -> GratisSpikeCard? in
            guard let itemID = item.id, seen.insert(itemID).inserted else { return nil }

            return GratisSpikeCard(
                id: .init(row: id, item: AnyHashable(itemID)),
                title: item.displayTitle,
                imageURL: item.imageSources(for: .landscape, size: .custom(width: 1600)).compactMap(\.url).first
            )
        }

        return GratisSpikeRow(id: id, title: nil, shape: .banner, cards: cards)
    }

    func spikeSelect(_ index: Int, router: Router.Wrapper, namespace: Namespace.ID) {
        guard viewModel.items.indices.contains(index) else { return }

        viewModel.items[index].libraryDidSelectElement(router: router, in: namespace)
    }
}

// MARK: - View

private struct GratisUIKitHomeSpikeView: UIViewControllerRepresentable {

    let groups: [any ContentGroup]
    let select: (any GratisSpikeRowSource, Int) -> Void
    let focusOnCard: (Bool) -> Void

    func makeUIViewController(context: Context) -> GratisUIKitHomeSpikeController {
        GratisUIKitHomeSpikeController()
    }

    func updateUIViewController(_ controller: GratisUIKitHomeSpikeController, context: Context) {
        controller.select = select
        controller.focusOnCard = focusOnCard
        controller.show(groups)
    }
}

final class GratisUIKitHomeSpikeController: UIViewController, UICollectionViewDelegate {

    var select: ((any GratisSpikeRowSource, Int) -> Void)?

    /// Told when a card gains focus or focus leaves the cards.
    var focusOnCard: ((Bool) -> Void)?

    private var isFocusOnCard = false

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<String, GratisSpikeCard.ID>!

    private var sources: [any GratisSpikeRowSource] = []
    private var rows: [String: GratisSpikeRow] = [:]
    private var cards: [GratisSpikeCard.ID: GratisSpikeCard] = [:]
    private var changes = Set<AnyCancellable>()
    private var isReloadQueued = false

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

        let cell = UICollectionView.CellRegistration<GratisSpikeCardCell, GratisSpikeCard.ID> { [weak self] cell, indexPath, id in
            guard let card = self?.cards[id] else { return }

            cell.show(card, row: indexPath.section)
        }

        let header = UICollectionView.SupplementaryRegistration<GratisSpikeHeader>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            guard let self, let rowID = self.dataSource.sectionIdentifier(for: indexPath.section) else { return }

            header.label.text = self.rows[rowID]?.title
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, id in
            collectionView.dequeueConfiguredReusableCell(using: cell, for: indexPath, item: id)
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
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

    /// Takes the page's rows. Each row's own changes are watched, as each SwiftUI row watches its view model.
    func show(_ groups: [any ContentGroup]) {
        let sources = groups.compactMap { $0 as? any GratisSpikeRowSource }
        let identity = sources.map { "\($0.id) \(ObjectIdentifier($0.spikeModel))" }

        guard identity != self.sources.map({ "\($0.id) \(ObjectIdentifier($0.spikeModel))" }) else { return }

        self.sources = sources
        changes.removeAll()

        for source in sources {
            source.spikeChanges
                .sink { [weak self] in self?.queueReload() }
                .store(in: &changes)
        }

        reload()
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

        let newRows = sources.map { $0.spikeRow() }.filter(\.cards.isNotEmpty)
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
            let shape = rowID.flatMap { self?.rows[$0]?.shape } ?? .portrait
            let size = shape.cardSize

            let item = NSCollectionLayoutItem(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalHeight(1))
            )
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .absolute(size.width), heightDimension: .absolute(size.height)),
                subitems: [item]
            )

            let section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = shape == .banner ? GratisBannerLayout.spacing : 40
            section.contentInsets = .init(
                top: shape == .banner ? GratisBannerLayout.verticalPadding : 24,
                leading: GratisBannerLayout.pageMargin,
                bottom: 50,
                trailing: GratisBannerLayout.pageMargin
            )

            if shape != .banner {
                section.boundarySupplementaryItems = [
                    NSCollectionLayoutBoundarySupplementaryItem(
                        layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(50)),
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
              let source = sources.first(where: { $0.id == rowID })
        else { return }

        select?(source, indexPath.item)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didUpdateFocusIn context: UICollectionViewFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        let onCard = context.nextFocusedIndexPath != nil

        guard onCard != isFocusOnCard else { return }

        isFocusOnCard = onCard
        focusOnCard?(onCard)
    }
}

// MARK: - Cells

private final class GratisSpikeCardCell: UICollectionViewCell {

    private let imageView = UIImageView()
    private var imageURL: URL?
    private var imageTask: ImageTask?
    private var loading: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.backgroundColor = UIColor(white: 0.12, alpha: 1)
        contentView.layer.cornerRadius = 12
        contentView.clipsToBounds = true

        imageView.frame = contentView.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        imageView.contentMode = .scaleAspectFill
        contentView.addSubview(imageView)

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ card: GratisSpikeCard, row: Int) {
        accessibilityLabel = card.title
        accessibilityIdentifier = "gratis-uikit-card-\(row)"

        guard card.imageURL != imageURL else { return }

        cancelLoading()
        imageURL = card.imageURL
        imageView.image = nil

        guard let url = card.imageURL else { return }

        if let cached = ImagePipeline.shared.cache[url] {
            imageView.image = cached.image
            return
        }

        let task = ImagePipeline.shared.imageTask(with: url)
        imageTask = task
        loading = Task { @MainActor [weak self] in
            guard let image = try? await task.image, self?.imageTask === task else { return }

            self?.imageView.image = image
        }
    }

    private func cancelLoading() {
        imageTask?.cancel()
        loading?.cancel()
        imageTask = nil
        loading = nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        cancelLoading()
        imageURL = nil
        imageView.image = nil
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)

        coordinator.addCoordinatedAnimations { [self] in
            transform = isFocused ? CGAffineTransform(scaleX: 1.08, y: 1.08) : .identity
        }
    }
}

private final class GratisSpikeHeader: UICollectionReusableView {

    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        label.font = .systemFont(ofSize: 38, weight: .semibold)
        label.textColor = .white
        label.frame = bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

#endif
