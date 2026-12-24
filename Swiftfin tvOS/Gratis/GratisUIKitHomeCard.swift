//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

#if DEBUG

import Nuke
import UIKit

// MARK: - Picture

/// A card's picture, decoded straight to the card's size in pixels, never at the picture's full size.
@MainActor
final class GratisUIKitCardPicture {

    /// The picture shown or being loaded, and the size it is decoded at.
    private var shown: (url: URL, pixelSize: CGSize)?
    private var imageTask: ImageTask?
    private var loading: Task<Void, Never>?

    /// Told whether the picture is there, each time that is decided.
    var isThere: ((Bool) -> Void)?

    /// Shows the picture in `imageView`. Nothing happens when that picture is already shown or loading.
    ///
    /// - Parameter cornerRadius: in pixels. When given, the picture is cut to exactly `pixelSize` and its corners are
    ///   made transparent, so tvOS's focused look can follow its shape (`masksFocusEffectToContents`).
    func show(_ url: URL?, pixelSize: CGSize, cornerRadius: CGFloat? = nil, in imageView: UIImageView) {
        guard url != shown?.url || pixelSize != shown?.pixelSize else { return }

        cancel()
        shown = url.map { ($0, pixelSize) }
        imageView.image = nil
        isThere?(false)

        guard let url else { return }

        var request = ImageRequest(url: url)
        request.thumbnail = .init(size: pixelSize, unit: .pixels, contentMode: .aspectFill)

        if let cornerRadius {
            request.processors = [
                ImageProcessors.Resize(size: pixelSize, unit: .pixels, contentMode: .aspectFill, crop: true, upscale: true),
                ImageProcessors.RoundedCorners(radius: cornerRadius, unit: .pixels),
            ]
        }

        if let cached = ImagePipeline.shared.cache[request] {
            imageView.image = cached.image
            isThere?(true)
            return
        }

        let task = ImagePipeline.shared.imageTask(with: request)
        imageTask = task
        loading = Task { @MainActor [weak self, weak imageView] in
            guard let image = try? await task.image, self?.imageTask === task else { return }

            imageView?.image = image
            self?.isThere?(true)
            Self.noteDecode(image, for: pixelSize)
        }
    }

    func cancel() {
        imageTask?.cancel()
        loading?.cancel()
        imageTask = nil
        loading = nil
    }

    func reset() {
        cancel()
        shown = nil
    }

    /// The card sizes whose first decoded picture has been noted.
    private static var notedSizes = Set<String>()

    /// For checking: the size the first picture of each card size was decoded at, in the debug status's notes.
    private static func noteDecode(_ image: UIImage, for size: CGSize) {
        let key = "\(Int(size.width)) x \(Int(size.height))"

        guard notedSizes.insert(key).inserted, let decoded = image.cgImage else { return }

        GratisHomeStore.shared.noteFocus("UIKit card picture decoded at \(decoded.width) x \(decoded.height) px for a card of \(key) px")
    }
}

// MARK: - Card

/// A card of a row on the UIKit home page, drawn as the SwiftUI card looks (`PosterButton`): the picture with its
/// marks, and the title and the line under it.
///
/// With focus the picture takes tvOS's own focused look, the lift, tilt, sheen and shadow that
/// `hoverEffect(.highlight)` gives the SwiftUI card. On Apple TV UIKit has no hover style, so the look comes from
/// `UIImageView.adjustsImageWhenAncestorFocused`, and the marks float with the picture in its overlay view. The
/// title moves down with the lifted picture, as under a SwiftUI card.
final class GratisUIKitHomeCardCell: UICollectionViewCell {

    /// The space between the picture and the title, as it measures on the SwiftUI page.
    static let labelGap: CGFloat = 24

    /// The words under a SwiftUI card: the title in footnote, the line under it in caption, medium.
    static let titleFont = UIFont.preferredFont(forTextStyle: .footnote)
    static let subtitleFont = UIFont.systemFont(
        ofSize: UIFont.preferredFont(forTextStyle: .caption1).pointSize,
        weight: .medium
    )

    /// The SwiftUI card keeps room for two title lines under every card, whatever it shows.
    static let labelHeight = (titleFont.lineHeight * 2 + 2).rounded(.up)

    /// The corner of a card's picture, as `posterCornerRadius` rounds the SwiftUI card's marks.
    static func cornerRadius(width: CGFloat, landscape: Bool) -> CGFloat {
        landscape ? width / 30 : width * 0.0375
    }

    private let shadowView = UIView()
    /// What shows while the picture loads, as the SwiftUI card's grey card.
    private let placeholderView = UIView()
    private let imageView = UIImageView()
    private let marks = GratisUIKitCardMarks()
    /// The SwiftUI card's hairline (`posterBorder`), which shows the edge of a dark picture.
    private let edge = CAShapeLayer()
    /// The corner tvOS draws a card's picture with, as measured in captures of both pages.
    private static let drawnCorner: CGFloat = 21
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let picture = GratisUIKitCardPicture()

    private var isLandscape = true

    /// Pieces of the look left out, to measure each on its own: `-GratisDebugCardOff` with a comma list of
    /// `shadow`, `focus` (tvOS's focused look), `mask` (that look cut to the picture's own shape), `clip` (the
    /// overlay's rounded clip), `edge` (the hairline), `marks` and `labels`.
    private static let piecesOff = Set(
        (UserDefaults.standard.string(forKey: "GratisDebugCardOff") ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    )

    override init(frame: CGRect) {
        super.init(frame: frame)

        // The SwiftUI card's resting shadow (`GratisCardShadow`): black at a third, 4 points of blur, 2 down. Here
        // from one path, so it needs no buffer of its own.
        shadowView.layer.shadowColor = UIColor.black.cgColor
        shadowView.layer.shadowOpacity = 0.33
        shadowView.layer.shadowRadius = 4
        shadowView.layer.shadowOffset = CGSize(width: 0, height: 2)
        contentView.addSubview(shadowView)

        placeholderView.backgroundColor = UIColor(white: 0.12, alpha: 1)
        placeholderView.layer.cornerCurve = .circular
        contentView.addSubview(placeholderView)
        // Its corners are less round than the picture tvOS draws, so it would show behind them.
        picture.isThere = { [weak self] in self?.placeholderView.isHidden = $0 }

        // The picture comes with its corners cut, and the focused look follows its shape. Clipping the image view
        // instead would cut the lifted picture to its resting frame.
        imageView.contentMode = .scaleAspectFill
        imageView.adjustsImageWhenAncestorFocused = true
        imageView.masksFocusEffectToContents = true
        contentView.addSubview(imageView)

        let overlay = imageView.overlayContentView
        overlay.layer.cornerCurve = .circular
        overlay.layer.masksToBounds = true
        marks.frame = overlay.bounds
        marks.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.addSubview(marks)

        edge.fillColor = nil
        edge.strokeColor = UIColor.white.withAlphaComponent(0.1).cgColor
        edge.lineWidth = 1
        overlay.layer.addSublayer(edge)

        // The page is always dark, so the words take the dark look's primary and secondary colours.
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        titleLabel.font = Self.titleFont
        titleLabel.textColor = UIColor.label.resolvedColor(with: dark)
        subtitleLabel.font = Self.subtitleFont
        subtitleLabel.textColor = UIColor.secondaryLabel.resolvedColor(with: dark)
        subtitleLabel.numberOfLines = 1

        contentView.addSubview(titleLabel)
        contentView.addSubview(subtitleLabel)

        shadowView.isHidden = Self.piecesOff.contains("shadow")
        imageView.adjustsImageWhenAncestorFocused = !Self.piecesOff.contains("focus")
        imageView.masksFocusEffectToContents = !Self.piecesOff.contains("mask")
        overlay.layer.masksToBounds = !Self.piecesOff.contains("clip")
        edge.isHidden = Self.piecesOff.contains("edge")
        marks.isHidden = Self.piecesOff.contains("marks")
        titleLabel.isHidden = Self.piecesOff.contains("labels")

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The picture's frame: the card's width, and the card's height without the words under it.
    private var pictureFrame: CGRect {
        CGRect(
            x: 0,
            y: 0,
            width: bounds.width,
            height: max(0, bounds.height - Self.labelGap - Self.labelHeight)
        )
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let frame = pictureFrame
        let radius = Self.cornerRadius(width: frame.width, landscape: isLandscape)

        imageView.frame = frame
        placeholderView.frame = frame
        placeholderView.layer.cornerRadius = radius
        imageView.overlayContentView.layer.cornerRadius = radius
        shadowView.frame = frame
        shadowView.layer.shadowPath = UIBezierPath(roundedRect: shadowView.bounds, cornerRadius: radius).cgPath

        edge.frame = imageView.overlayContentView.bounds
        edge.path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: frame.size), cornerRadius: Self.drawnCorner).cgPath

        // The words under the picture. Placed by bounds and centre, so the move down with focus is kept. The width is
        // rounded up: a title that just fits the SwiftUI card was cut short by a part of a point.
        let width = bounds.width.rounded(.up)
        let titleHeight = min(
            titleLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height,
            Self.titleFont.lineHeight * CGFloat(titleLabel.numberOfLines) + 1
        ).rounded(.up)
        titleLabel.bounds = CGRect(x: 0, y: 0, width: width, height: titleHeight)
        titleLabel.center = CGPoint(x: width / 2, y: frame.maxY + Self.labelGap + titleHeight / 2)

        let subtitleHeight = Self.subtitleFont.lineHeight.rounded(.up)
        subtitleLabel.bounds = CGRect(x: 0, y: 0, width: width, height: subtitleHeight)
        subtitleLabel.center = CGPoint(x: width / 2, y: frame.maxY + Self.labelGap + titleHeight + 2 + subtitleHeight / 2)
    }

    /// What the long press menu lifts: the picture with its marks, without the words, as the SwiftUI card's menu does on
    /// Apple TV.
    var menuPreview: UITargetedPreview {
        let parameters = UIPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = UIBezierPath(
            roundedRect: imageView.bounds,
            cornerRadius: Self.cornerRadius(width: imageView.bounds.width, landscape: isLandscape)
        )

        return UITargetedPreview(view: imageView, parameters: parameters)
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)

        // As under a SwiftUI card, the words move down by as much as the lifted picture grows below.
        let drop = isFocused ? max(0, imageView.focusedFrameGuide.layoutFrame.maxY - imageView.frame.maxY) : 0
        let move = CGAffineTransform(translationX: 0, y: drop)

        coordinator.addCoordinatedAnimations { [self] in
            titleLabel.transform = move
            subtitleLabel.transform = move
        }
    }

    func show(_ card: GratisSpikeCard, landscape: Bool, row: Int) {
        accessibilityIdentifier = "gratis-uikit-card-\(row)"

        if landscape != isLandscape {
            isLandscape = landscape
            setNeedsLayout()
        }

        let look = card.look
        accessibilityLabel = look?.accessibilityLabel ?? card.title
        accessibilityValue = look?.accessibilityValue

        let title = look.map(\.title) ?? card.title
        let subtitle = look?.subtitle
        titleLabel.text = title
        titleLabel.numberOfLines = subtitle == nil ? 2 : 1
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle == nil || Self.piecesOff.contains("labels")
        setNeedsLayout()

        marks.show(look, landscape: landscape)

        // The corner at the picture's pixel size: the card's corner scaled as the picture is.
        let width = landscape ? GratisSpikeRow.Shape.landscape.cardSize.width : GratisSpikeRow.Shape.portrait.cardSize.width
        let corner = Self.cornerRadius(width: width, landscape: landscape) * card.pixelSize.width / width
        picture.show(card.imageURL, pixelSize: card.pixelSize, cornerRadius: corner, in: imageView)
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        picture.reset()
        imageView.image = nil
        titleLabel.transform = .identity
        subtitleLabel.transform = .identity
    }
}

// MARK: - Marks

/// The marks on a card's picture, as `PosterIndicatorsOverlay` draws them on Apple TV: the acid corner or the count
/// of episodes not watched, the watched, favourite and recording marks, and the time left with its bar.
private final class GratisUIKitCardMarks: UIView {

    /// `AdaptiveLayout.indicatorSize` and `Quadrant`'s corner on Apple TV.
    private static let size: CGFloat = 45
    private static let quadrantCorner: CGFloat = 18
    /// The space around the time left and its bar (`ProgressIndicator`'s inset on Apple TV).
    private static let inset: CGFloat = 10
    private static let barHeight: CGFloat = 6

    private static let acid = UIColor.gratisAcid
    private static let ink = UIColor.gratisInk

    private let unplayedShape = CAShapeLayer()
    private let unplayedCount = UILabel()
    private let gradient = CAGradientLayer()
    private let runtime = UILabel()
    private let track = CAShapeLayer()
    private let fill = CAShapeLayer()
    private var items: [MarkItem] = []

    private var look: GratisHomeCardLook?
    private var isLandscape = true

    override init(frame: CGRect) {
        super.init(frame: frame)

        isUserInteractionEnabled = false
        isAccessibilityElement = false

        gradient.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.65).cgColor]
        layer.addSublayer(gradient)

        unplayedShape.fillColor = Self.acid.cgColor
        layer.addSublayer(unplayedShape)

        unplayedCount.font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize, weight: .semibold)
        unplayedCount.textColor = Self.ink
        unplayedCount.textAlignment = .center
        addSubview(unplayedCount)

        // Footnote, rounded, semibold, with digits of one width.
        let digits = UIFont.monospacedDigitSystemFont(
            ofSize: UIFont.preferredFont(forTextStyle: .footnote).pointSize,
            weight: .semibold
        )
        runtime.font = digits.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 0) } ?? digits
        runtime.textColor = .white
        runtime.textAlignment = .center
        runtime.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        runtime.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        runtime.layer.borderWidth = 0.5
        runtime.layer.masksToBounds = true
        addSubview(runtime)

        track.fillColor = Self.acid.withAlphaComponent(0.1).cgColor
        fill.fillColor = Self.acid.cgColor
        layer.addSublayer(track)
        layer.addSublayer(fill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ look: GratisHomeCardLook?, landscape: Bool) {
        guard look != self.look || landscape != isLandscape else { return }

        self.look = look
        isLandscape = landscape

        let marks = look?.marks ?? []
        let isFloating = look?.progress != nil

        if items.map(\.mark) != marks || items.first?.isFloating != isFloating {
            items.forEach { $0.removeFromSuperview() }
            // Anchored in the corner is the first mark; each one after it sits to its leading side, underneath.
            items = marks.map { MarkItem(mark: $0, isFloating: isFloating) }
            for item in items.reversed() {
                addSubview(item)
            }
        }

        if case let .count(count) = look?.unplayed {
            unplayedCount.text = count.description
        } else {
            unplayedCount.text = nil
        }

        runtime.text = look?.progress?.label

        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let bounds = bounds
        let size = Self.size

        // Not watched: the acid corner, or the count on an acid tab.
        switch look?.unplayed {
        case .corner:
            let path = UIBezierPath()
            path.move(to: CGPoint(x: bounds.maxX - size, y: bounds.minY))
            path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY))
            path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY + size))
            path.close()
            unplayedShape.path = path.cgPath
            unplayedShape.isHidden = false
            unplayedCount.isHidden = true

        case .count:
            let width = max(size, unplayedCount.intrinsicContentSize.width + size * 0.32)
            let tab = CGRect(x: bounds.maxX - width, y: bounds.minY, width: width, height: size)
            unplayedShape.path = UIBezierPath(
                roundedRect: tab,
                byRoundingCorners: .bottomLeft,
                cornerRadii: CGSize(width: Self.quadrantCorner, height: Self.quadrantCorner)
            ).cgPath
            unplayedShape.isHidden = false
            unplayedCount.frame = tab
            unplayedCount.isHidden = false

        case nil:
            unplayedShape.isHidden = true
            unplayedCount.isHidden = true
        }

        guard let progress = look?.progress else {
            gradient.isHidden = true
            runtime.isHidden = true
            track.isHidden = true
            fill.isHidden = true
            layoutItems(trailing: bounds.maxX, bottom: bounds.maxY)
            return
        }

        gradient.isHidden = false
        track.isHidden = false
        fill.isHidden = false

        if isLandscape {
            // The time left on a dark capsule, the marks floating at the trailing end, and the bar under both.
            runtime.isHidden = false
            let text = runtime.intrinsicContentSize
            let runtimeSize = CGSize(width: text.width + 24, height: text.height + 10)
            let rowHeight = max(runtimeSize.height, items.isEmpty ? 0 : size)
            let barFrame = CGRect(
                x: bounds.minX + 5,
                y: bounds.maxY - 5 - Self.barHeight,
                width: bounds.width - 10,
                height: Self.barHeight
            )
            let rowBottom = barFrame.minY - Self.inset
            let blockTop = rowBottom - rowHeight

            runtime.frame = CGRect(
                x: bounds.minX + Self.inset,
                y: rowBottom - rowHeight + (rowHeight - runtimeSize.height) / 2,
                width: runtimeSize.width,
                height: runtimeSize.height
            )
            runtime.layer.cornerRadius = runtimeSize.height / 2
            layoutItems(trailing: bounds.maxX - Self.inset, bottom: rowBottom - (rowHeight - size) / 2)

            gradient.frame = CGRect(x: bounds.minX, y: blockTop, width: bounds.width, height: bounds.maxY - blockTop)
            track.path = UIBezierPath(roundedRect: barFrame, cornerRadius: Self.barHeight / 2).cgPath
            let filled = CGRect(origin: barFrame.origin, size: CGSize(width: barFrame.width * progress.fraction, height: Self.barHeight))
            // Rounded at its start only, as `CapsuleProgressViewStyle` draws it.
            fill.path = UIBezierPath(
                roundedRect: filled,
                byRoundingCorners: [.topLeft, .bottomLeft],
                cornerRadii: CGSize(width: Self.barHeight / 2, height: Self.barHeight / 2)
            ).cgPath
        } else {
            // The marks floating above a bar the full width of the picture.
            runtime.isHidden = true
            let barFrame = CGRect(x: bounds.minX, y: bounds.maxY - Self.barHeight, width: bounds.width, height: Self.barHeight)
            let blockTop = items.isEmpty ? barFrame.minY : barFrame.minY - Self.inset - size

            layoutItems(trailing: bounds.maxX - Self.inset, bottom: barFrame.minY - Self.inset)

            gradient.frame = CGRect(x: bounds.minX, y: blockTop, width: bounds.width, height: bounds.maxY - blockTop)
            track.path = nil
            fill.path = UIBezierPath(
                rect: CGRect(origin: barFrame.origin, size: CGSize(width: barFrame.width * progress.fraction, height: Self.barHeight))
            ).cgPath
        }
    }

    /// The marks in a row ending at `trailing`, the first in the corner, each one after it to its leading side.
    private func layoutItems(trailing: CGFloat, bottom: CGFloat) {
        var end = trailing

        for (index, item) in items.enumerated() {
            let width = item.width
            item.frame = CGRect(x: end - width, y: bottom - Self.size, width: width, height: Self.size)
            item.reachesUnderNeighbour = index > 0
            end -= width
        }
    }
}

/// One mark: a symbol on a coloured tab, or on a capsule when it floats over the time left.
private final class MarkItem: UIView {

    let mark: GratisHomeCardLook.Mark
    let isFloating: Bool

    /// A mark after the first reaches under the one at its trailing side, as `QuadrantItem` does.
    var reachesUnderNeighbour = false {
        didSet { setNeedsLayout() }
    }

    private let shape = CAShapeLayer()
    private let symbol = UIImageView()

    private static let size: CGFloat = 45
    private static let corner: CGFloat = 18

    init(mark: GratisHomeCardLook.Mark, isFloating: Bool) {
        self.mark = mark
        self.isFloating = isFloating
        super.init(frame: .zero)

        let color: UIColor = switch mark {
        case .recording: .systemRed
        case .favorite: .systemPink
        case .played: .gratisAcid
        }
        let name = switch mark {
        case .recording: "record.circle"
        case .favorite: "heart.fill"
        case .played: "checkmark"
        }
        let weight: UIImage.SymbolWeight = mark == .played ? .bold : .semibold

        shape.fillColor = color.cgColor
        layer.addSublayer(shape)

        symbol.image = UIImage(
            systemName: name,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: Self.size * 0.52, weight: weight)
        )
        symbol.tintColor = color.overlayColor
        symbol.contentMode = .center
        addSubview(symbol)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var width: CGFloat {
        max(Self.size, (symbol.image?.size.width ?? 0) + Self.size * 0.32)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        symbol.frame = bounds
        let reach = reachesUnderNeighbour ? (isFloating ? Self.size : Self.corner) : 0
        let background = CGRect(x: 0, y: 0, width: bounds.width + reach, height: bounds.height)

        shape.path = if isFloating {
            UIBezierPath(roundedRect: background, cornerRadius: bounds.height / 2).cgPath
        } else {
            UIBezierPath(
                roundedRect: background,
                byRoundingCorners: .topLeft,
                cornerRadii: CGSize(width: Self.corner, height: Self.corner)
            ).cgPath
        }
    }
}

// MARK: - Banner

/// A banner card. Day 4 of the rebuild draws it as the SwiftUI banner; until then it is its picture, lifted by the
/// banner's own focus scale.
final class GratisUIKitBannerCell: UICollectionViewCell {

    private let imageView = UIImageView()
    private let picture = GratisUIKitCardPicture()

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
        picture.show(card.imageURL, pixelSize: card.pixelSize, in: imageView)
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        picture.reset()
        imageView.image = nil
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)

        let scale = GratisBannerLayout.focusScale

        coordinator.addCoordinatedAnimations { [self] in
            transform = isFocused ? CGAffineTransform(scaleX: scale, y: scale) : .identity
        }
    }
}

#endif
